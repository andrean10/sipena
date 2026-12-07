<template>
    <div class="mx-auto max-w-6xl space-y-6">
        <div>
            <h1 class="text-2xl font-bold text-highlighted">Dashboard</h1>
            <p class="text-sm text-muted">Ringkasan penggunaan nomor surat Kanwil Ditjenim Riau.</p>
        </div>

        <div class="grid grid-cols-2 gap-4 lg:grid-cols-4">
            <UCard v-for="card in summaryCards" :key="card.label">
                <div class="flex items-center gap-3">
                    <div class="flex size-11 shrink-0 items-center justify-center rounded-xl" :class="card.box">
                        <UIcon :name="card.icon" class="size-6" />
                    </div>
                    <div class="min-w-0">
                        <p class="truncate text-xs text-muted">{{ card.label }}</p>
                        <USkeleton v-if="loading && !card.value" class="mt-1 h-7 w-12" />
                        <p v-else class="text-2xl font-bold text-highlighted">{{ card.value }}</p>
                    </div>
                </div>
            </UCard>
        </div>

        <UCard>
            <template #header>
                <div class="flex items-center justify-between">
                    <h2 class="font-semibold text-highlighted">Surat Terbaru</h2>
                    <UButton to="/admin/riwayat-surat" label="Lihat semua" trailing-icon="i-lucide-arrow-right" variant="link" />
                </div>
            </template>
            <UTable :data="latestSurat" :columns="columns" :loading="loading">
                <template #empty>
                    <p class="py-6 text-center text-muted">Belum ada surat.</p>
                </template>
            </UTable>
        </UCard>
    </div>
</template>

<script setup lang="ts">
    import { computed, h, onMounted } from 'vue';
    import type { TableColumn } from '@nuxt/ui';
    import type { AdminSurat } from '@/composables/useSipenaAdmin';

    definePageMeta({ layout: 'dashboard-layout' });
    useHead({ title: 'Dashboard Admin' });

    const { loading, pegawai, kodeSurat, surat, totalSuratBulanIni, fetchDashboardData } = useSipenaAdmin();
    onMounted(fetchDashboardData);

    const latestSurat = computed(() => surat.value.slice(0, 6));
    const activeKodeCount = computed(() => kodeSurat.value.filter((item) => item.aktif).length);

    const summaryCards = computed(() => [
        { label: 'Total Surat', value: surat.value.length, icon: 'i-lucide-mail', box: 'bg-primary/10 text-primary' },
        { label: 'Surat Bulan Ini', value: totalSuratBulanIni.value, icon: 'i-lucide-calendar-check', box: 'bg-success/10 text-success' },
        { label: 'Total Pegawai', value: pegawai.value.length, icon: 'i-lucide-users', box: 'bg-info/10 text-info' },
        { label: 'Kode Surat Aktif', value: activeKodeCount.value, icon: 'i-lucide-folder-tree', box: 'bg-secondary/10 text-secondary' },
    ]);

    const fmt = (d: string) => (d ? new Date(d).toLocaleDateString('id-ID', { day: '2-digit', month: 'short', year: 'numeric' }) : '-');

    const columns: TableColumn<AdminSurat>[] = [
        { accessorKey: 'nomor_lengkap', header: 'Nomor', cell: ({ row }) => h('span', { class: 'font-mono font-semibold text-primary' }, row.original.nomor_lengkap) },
        { id: 'pegawai', header: 'Pegawai', cell: ({ row }) => row.original.pegawai?.nama ?? '-' },
        { accessorKey: 'hal', header: 'Hal', cell: ({ row }) => h('span', { class: 'line-clamp-1 max-w-xs' }, row.original.hal) },
        { accessorKey: 'tanggal_surat', header: 'Tanggal', cell: ({ row }) => fmt(row.original.tanggal_surat) },
    ];
</script>
