-- DATA DUMMY untuk staging. Jangan pakai data pegawai asli di sini.
-- Kata kunci staging: uji-staging-123 (ganti kalau perlu: update kata_kunci_verifikasi set kode_unik_hash = crypt('baru', gen_salt('bf')))

insert into public.pegawai (nip, nama, jabatan) values
    ('900000000000000001', 'Pegawai Uji Satu', 'Staf'),
    ('900000000000000002', 'Pegawai Uji Dua', 'Analis'),
    ('900000000000000003', 'Pegawai Uji Tiga (Nonaktif)', 'Staf')
on conflict (nip) do nothing;
update public.pegawai set aktif = false where nip = '900000000000000003';

insert into public.kode_surat (kode, nama) values
    ('KP.03.02', 'Mutasi dan Kepangkatan Pegawai'),
    ('HK.02.01', 'Pertimbangan Hukum'),
    ('UM.01.03', 'Pengelolaan Surat Keluar'),
    ('PR.01.01', 'Rencana Pembangunan Jangka Panjang')
on conflict (kode) do nothing;

insert into public.kata_kunci_verifikasi (kode_unik_hash)
select extensions.crypt('uji-staging-123', extensions.gen_salt('bf'))
where not exists (select 1 from public.kata_kunci_verifikasi);
