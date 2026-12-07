<template>
    <div class="mx-auto max-w-6xl space-y-6">
        <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
                <h1 class="text-2xl font-bold text-highlighted">Pegawai</h1>
                <p class="text-sm text-muted">{{ pegawai.length }} pegawai terdaftar.</p>
            </div>
            <UButton icon="i-lucide-plus" label="Tambah Pegawai" @click="openForm()" />
        </div>

        <UCard>
            <UInput v-model="search" icon="i-lucide-search" placeholder="Cari NIP, nama, atau jabatan…" class="mb-4 w-full sm:max-w-sm" />
            <UTable :data="filtered" :columns="columns" :loading="loading">
                <template #empty><p class="py-6 text-center text-muted">Tidak ada data.</p></template>
                <template #aksi-cell="{ row }">
                    <div class="flex justify-end gap-1">
                        <UButton icon="i-lucide-pencil" color="neutral" variant="ghost" aria-label="Edit" @click="openForm(row.original)" />
                        <UButton icon="i-lucide-trash-2" color="error" variant="ghost" aria-label="Hapus" @click="deleteTarget = row.original" />
                    </div>
                </template>
            </UTable>
        </UCard>

        <UModal v-model:open="showForm" :title="form.id ? 'Edit Pegawai' : 'Tambah Pegawai'">
            <template #body>
                <form id="pegawai-form" class="space-y-4" @submit.prevent="submitForm">
                    <UFormField label="NIP" required><UInput v-model="form.nip" maxlength="18" class="w-full" /></UFormField>
                    <UFormField label="Nama" required><UInput v-model="form.nama" class="w-full" /></UFormField>
                    <UFormField label="Jabatan"><UInput v-model="form.jabatan" class="w-full" /></UFormField>
                </form>
            </template>
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="showForm = false" />
                <UButton type="submit" form="pegawai-form" label="Simpan" :loading="loading" :disabled="!form.nip.trim() || !form.nama.trim()" />
            </template>
        </UModal>

        <UModal v-model:open="deleteOpen" title="Hapus Pegawai" :description="`Hapus ${deleteTarget?.nama}? Tindakan ini tidak dapat dibatalkan.`">
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="deleteTarget = null" />
                <UButton color="error" label="Hapus" :loading="loading" @click="removePegawai" />
            </template>
        </UModal>
    </div>
</template>

<script setup lang="ts">
    import { computed, onMounted, reactive, ref } from 'vue';
    import type { TableColumn } from '@nuxt/ui';
    import type { AdminPegawai } from '@/composables/useSipenaAdmin';

    definePageMeta({ layout: 'dashboard-layout' });
    useHead({ title: 'Pegawai' });

    const { loading, pegawai, fetchPegawai, savePegawai, deletePegawai } = useSipenaAdmin();
    const search = ref('');
    const showForm = ref(false);
    const deleteTarget = ref<AdminPegawai | null>(null);
    const deleteOpen = computed({ get: () => !!deleteTarget.value, set: (v) => { if (!v) deleteTarget.value = null; } });
    const form = reactive({ id: 0, nip: '', nama: '', jabatan: '' });

    onMounted(fetchPegawai);

    const filtered = computed(() => {
        const k = search.value.toLowerCase();
        return pegawai.value.filter((i) => [i.nip, i.nama, i.jabatan || ''].join(' ').toLowerCase().includes(k));
    });

    const columns: TableColumn<AdminPegawai>[] = [
        { accessorKey: 'nip', header: 'NIP' },
        { accessorKey: 'nama', header: 'Nama' },
        { accessorKey: 'jabatan', header: 'Jabatan' },
        { id: 'aksi', header: '' },
    ];

    const openForm = (item?: AdminPegawai) => {
        Object.assign(form, { id: item?.id ?? 0, nip: item?.nip ?? '', nama: item?.nama ?? '', jabatan: item?.jabatan ?? '' });
        showForm.value = true;
    };
    const submitForm = async () => {
        await savePegawai({ ...form, id: form.id || undefined });
        showForm.value = false;
    };
    const removePegawai = async () => {
        if (!deleteTarget.value) return;
        await deletePegawai(deleteTarget.value.id);
        deleteTarget.value = null;
    };
</script>
