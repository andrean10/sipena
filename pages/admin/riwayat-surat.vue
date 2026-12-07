<template>
    <div class="mx-auto max-w-6xl space-y-6">
        <div>
            <h1 class="text-2xl font-bold text-highlighted">Riwayat Surat</h1>
            <p class="text-sm text-muted">{{ surat.length }} nomor surat telah diambil.</p>
        </div>

        <UCard>
            <UInput v-model="search" icon="i-lucide-search" placeholder="Cari nomor, pegawai, atau hal…" class="mb-4 w-full sm:max-w-sm" />
            <UTable :data="filtered" :columns="columns" :loading="loading">
                <template #empty><p class="py-6 text-center text-muted">Tidak ada data.</p></template>
                <template #aksi-cell="{ row }">
                    <div class="flex justify-end gap-1">
                        <UButton icon="i-lucide-eye" color="neutral" variant="ghost" aria-label="Detail" @click="detailTarget = row.original" />
                        <UButton icon="i-lucide-pencil" color="neutral" variant="ghost" aria-label="Edit hal" @click="openEdit(row.original)" />
                        <UButton icon="i-lucide-trash-2" color="error" variant="ghost" aria-label="Hapus" @click="deleteTarget = row.original" />
                    </div>
                </template>
            </UTable>
        </UCard>

        <UModal v-model:open="detailOpen" title="Detail Surat">
            <template #body>
                <dl v-if="detailTarget" class="divide-y divide-default text-sm">
                    <div v-for="r in detailRows" :key="r.label" class="flex justify-between gap-4 py-2">
                        <dt class="text-muted">{{ r.label }}</dt>
                        <dd class="text-right font-medium text-highlighted">{{ r.value }}</dd>
                    </div>
                </dl>
            </template>
        </UModal>

        <UModal v-model:open="showForm" title="Edit Perihal Surat" description="Nomor tidak dapat diubah agar urutan tetap konsisten.">
            <template #body>
                <form id="surat-form" @submit.prevent="submitForm">
                    <UFormField label="Hal" required><UTextarea v-model="form.hal" :rows="3" class="w-full" /></UFormField>
                </form>
            </template>
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="showForm = false" />
                <UButton type="submit" form="surat-form" label="Simpan" :loading="loading" :disabled="!form.hal.trim()" />
            </template>
        </UModal>

        <UModal v-model:open="deleteOpen" title="Hapus Surat" :description="`Hapus surat ${deleteTarget?.nomor_lengkap}?`">
            <template #footer>
                <UButton color="neutral" variant="outline" label="Batal" @click="deleteTarget = null" />
                <UButton color="error" label="Hapus" :loading="loading" @click="removeSurat" />
            </template>
        </UModal>
    </div>
</template>

<script setup lang="ts">
    import { computed, h, onMounted, reactive, ref } from 'vue';
    import type { TableColumn } from '@nuxt/ui';
    import type { AdminSurat } from '@/composables/useSipenaAdmin';

    definePageMeta({ layout: 'dashboard-layout' });
    useHead({ title: 'Riwayat Surat' });

    const { loading, surat, fetchSurat, saveSurat, deleteSurat } = useSipenaAdmin();
    const search = ref('');
    const showForm = ref(false);
    const detailTarget = ref<AdminSurat | null>(null);
    const deleteTarget = ref<AdminSurat | null>(null);
    const detailOpen = computed({ get: () => !!detailTarget.value, set: (v) => { if (!v) detailTarget.value = null; } });
    const deleteOpen = computed({ get: () => !!deleteTarget.value, set: (v) => { if (!v) deleteTarget.value = null; } });
    const editTarget = ref<AdminSurat | null>(null);
    const form = reactive({ hal: '' });

    onMounted(fetchSurat);

    const fmt = (d: string) => (d ? new Date(d).toLocaleDateString('id-ID', { day: '2-digit', month: 'short', year: 'numeric' }) : '-');
    const fmtTime = (d: string) => (d ? new Date(d).toLocaleString('id-ID', { day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '-');

    const filtered = computed(() => {
        const k = search.value.toLowerCase();
        return surat.value.filter((i) =>
            [i.nomor_lengkap, i.kode_surat?.kode || '', i.kode_surat?.nama || '', i.pegawai?.nama || '', i.pegawai?.nip || '', i.hal].join(' ').toLowerCase().includes(k),
        );
    });

    const columns: TableColumn<AdminSurat>[] = [
        { accessorKey: 'nomor_lengkap', header: 'Nomor', cell: ({ row }) => h('span', { class: 'font-mono font-semibold text-primary' }, row.original.nomor_lengkap) },
        { id: 'pegawai', header: 'Pegawai', cell: ({ row }) => row.original.pegawai?.nama ?? '-' },
        { accessorKey: 'hal', header: 'Hal', cell: ({ row }) => h('span', { class: 'line-clamp-2 max-w-xs' }, row.original.hal) },
        { accessorKey: 'tanggal_surat', header: 'Tanggal', cell: ({ row }) => fmt(row.original.tanggal_surat) },
        { id: 'aksi', header: '' },
    ];

    const detailRows = computed(() => {
        const s = detailTarget.value;
        if (!s) return [];
        return [
            { label: 'Nomor Lengkap', value: s.nomor_lengkap },
            { label: 'Nomor Urut', value: s.nomor_urut },
            { label: 'Kode Surat', value: `${s.kode_surat?.kode || '-'} - ${s.kode_surat?.nama || '-'}` },
            { label: 'Pegawai', value: `${s.pegawai?.nama || '-'} (${s.pegawai?.nip || '-'})` },
            { label: 'Periode', value: s.periode?.nama_periode || '-' },
            { label: 'Hal', value: s.hal },
            { label: 'Tanggal Surat', value: fmt(s.tanggal_surat) },
            { label: 'Diambil Pada', value: fmtTime(s.tanggal_pengambilan) },
        ];
    });

    const openEdit = (item: AdminSurat) => {
        editTarget.value = item;
        form.hal = item.hal;
        showForm.value = true;
    };
    const submitForm = async () => {
        const t = editTarget.value;
        if (!t) return;
        await saveSurat({ ...t, hal: form.hal });
        showForm.value = false;
    };
    const removeSurat = async () => {
        if (!deleteTarget.value) return;
        await deleteSurat(deleteTarget.value.id);
        deleteTarget.value = null;
    };
</script>
