-- Perbaikan untuk 20261208000001: hak EXECUTE bawaan PUBLIC masih melekat di fungsi internal
-- (ALTER DEFAULT PRIVILEGES ... IN SCHEMA tidak bisa mencabut hak PUBLIC bawaan Postgres).
-- Tanpa ini, anon bisa memanggil proses_ambil_nomor langsung dan melewati verifikasi kata kunci.

revoke execute on function public.proses_ambil_nomor(date, bigint, bigint, text) from public, anon, authenticated;
revoke execute on function public.format_nomor_surat(text, integer) from public, anon, authenticated;
revoke execute on function public.ip_klien() from public, anon, authenticated;
revoke execute on function public.tanggal_efektif_surat(date) from public, anon, authenticated;
revoke execute on function public.set_updated_at() from public, anon, authenticated;

-- Fungsi baru ke depan: tidak otomatis bisa dieksekusi PUBLIC (tanpa "in schema" supaya benar-benar mencabut default global).
alter default privileges revoke execute on functions from public;
