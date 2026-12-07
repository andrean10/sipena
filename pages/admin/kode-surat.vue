<template>
    <div class="mx-auto max-w-6xl space-y-6">
        <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
                <h1 class="text-2xl font-bold text-highlighted">Kode Surat</h1>
                <p class="text-sm text-muted">{{ activeCount }} aktif · {{ inactiveCount }} nonaktif</p>
            </div>
            <UButton icon="i-lucide-plus" label="Tambah Kode" @click="openForm()" />
        </div>

        <UCard>
            <div class="mb-4 flex flex-wrap gap-3">
                <UInput v-model="search" icon="i-lucide-search" placeholder="Cari kode atau nama…" class="w-full sm:max-w-sm" />
                <USelect v-model="statusFilter" :items="statusItems" class="w-40" />
            </div>
            <UTable :data="filtered" :columns="columns" :loading="loading">
                <template #empty><p class="py-6 text-center text-muted">Tidak ada data.</p></template>
                <template #aktif-cell="{ row }">
                    <UBadge :color="row.original.aktif ? 'success' : 'neutral'" variant="subtle" :label="row.original.aktif ? 'Aktif' : 'Nonaktif'" />
                </template>
                <template #aksi-cell="{ row }">
                    <div class="flex justify-end gap-1">
                        <UButton :icon="row.original.aktif ? 'i-lucide-toggle-right' : 'i-lucide-toggle-left'" color="neutral" variant="ghost" aria-label="Ubah status" @click="toggleStatus(row.original)" />
                        <UButton icon="i-lucide-pencil" color="neutral" variant="ghost" aria-label="Edit" @click="openForm(row.original)" />
                        <UButton icon="i-lucide-trash-2" color="error" variant="ghost" aria-label="Hapus" @click="deleteTarget = row.original" />
                    </div>
                </template>
            </UTable>
        </UCard>

        <UModal v-model:open="showForm" :title="form.id ? 'Edit Kode Surat' : 'Tambah Kode Surat'">
            <template #body>
                <form id="kode-form" class="space-y-4" @submit.prevent="submitForm">
                    <UFormField label="Kode" required><UInput v-model="form.kode" class="w-full" /></UFormField>
                    <UFormField label="Nama" required><UInput v-model="form.nama" class="w-full" /></UFormField>
                    <USwitch v-model="form.aktif" label="Aktif" />
                </form>
            </template>
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="showForm = false" />
                <UButton type="submit" form="kode-form" label="Simpan" :loading="loading" :disabled="!isFormValid" />
            </template>
        </UModal>

        <UModal v-model:open="deleteOpen" title="Hapus Kode Surat" :description="`Hapus ${deleteTarget?.kode}? Tindakan ini tidak dapat dibatalkan.`">
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="deleteTarget = null" />
                <UButton color="error" label="Hapus" :loading="loading" @click="removeKodeSurat" />
            </template>
        </UModal>
    </div>
</template>

<script setup lang="ts">
    import { computed, h, onMounted, reactive, ref } from 'vue';
    import type { TableColumn } from '@nuxt/ui';
    import type { AdminKodeSurat } from '@/composables/useSipenaAdmin';

    definePageMeta({ layout: 'dashboard-layout' });
    useHead({ title: 'Kode Surat' });

    const { loading, kodeSurat, fetchKodeSurat, saveKodeSurat, deleteKodeSurat } = useSipenaAdmin();
    const search = ref('');
    const statusFilter = ref<'all' | 'active' | 'inactive'>('all');
    const statusItems = [
        { label: 'Semua', value: 'all' },
        { label: 'Aktif', value: 'active' },
        { label: 'Nonaktif', value: 'inactive' },
    ];
    const showForm = ref(false);
    const deleteTarget = ref<AdminKodeSurat | null>(null);
    const deleteOpen = computed({ get: () => !!deleteTarget.value, set: (v) => { if (!v) deleteTarget.value = null; } });
    const form = reactive({ id: 0, kode: '', nama: '', aktif: true });

    onMounted(fetchKodeSurat);

    const activeCount = computed(() => kodeSurat.value.filter((i) => i.aktif).length);
    const inactiveCount = computed(() => kodeSurat.value.length - activeCount.value);
    const isFormValid = computed(() => form.kode.trim() && form.nama.trim());

    const filtered = computed(() => {
        const k = search.value.toLowerCase();
        return kodeSurat.value.filter((i) => {
            const okText = [i.kode, i.nama].join(' ').toLowerCase().includes(k);
            const okStatus = statusFilter.value === 'all' || (statusFilter.value === 'active') === i.aktif;
            return okText && okStatus;
        });
    });

    const columns: TableColumn<AdminKodeSurat>[] = [
        { accessorKey: 'kode', header: 'Kode', cell: ({ row }) => h('span', { class: 'font-mono font-semibold text-primary' }, row.original.kode) },
        { accessorKey: 'nama', header: 'Nama' },
        { accessorKey: 'aktif', header: 'Status' },
        { id: 'aksi', header: '' },
    ];

    const openForm = (item?: AdminKodeSurat) => {
        Object.assign(form, { id: item?.id ?? 0, kode: item?.kode ?? '', nama: item?.nama ?? '', aktif: item?.aktif ?? true });
        showForm.value = true;
    };
    const submitForm = async () => {
        await saveKodeSurat({ ...form, id: form.id || undefined });
        showForm.value = false;
    };
    const toggleStatus = (item: AdminKodeSurat) => saveKodeSurat({ ...item, aktif: !item.aktif });
    const removeKodeSurat = async () => {
        if (!deleteTarget.value) return;
        await deleteKodeSurat(deleteTarget.value.id);
        deleteTarget.value = null;
    };
</script>
