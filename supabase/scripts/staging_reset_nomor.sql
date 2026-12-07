-- HANYA UNTUK STAGING. Jangan dijalankan di production: menghapus riwayat surat dan counter.
-- Fungsi ini tidak bisa dipanggil dari browser (tanpa hak execute untuk anon/authenticated),
-- hanya dari SQL editor atau service_role.

create or replace function public.reset_nomor_kode_surat(p_kode text, p_periode_id bigint default null)
    returns text
    language plpgsql security definer
    set search_path to 'public'
as $$
declare
    v_id bigint;
    v_surat integer;
    v_counter integer;
begin
    select id into v_id from kode_surat where kode = p_kode;
    if v_id is null then
        raise exception 'Kode surat % tidak ditemukan', p_kode;
    end if;
    delete from surat where kode_surat_id = v_id and (p_periode_id is null or periode_id = p_periode_id);
    get diagnostics v_surat = row_count;
    delete from nomor_surat_counter where kode_surat_id = v_id and (p_periode_id is null or periode_id = p_periode_id);
    get diagnostics v_counter = row_count;
    return format('Reset %s: %s surat dan %s counter dihapus', p_kode, v_surat, v_counter);
end;
$$;

create or replace function public.reset_semua_nomor()
    returns text
    language plpgsql security definer
    set search_path to 'public'
as $$
declare
    v_surat integer;
    v_counter integer;
begin
    delete from surat;
    get diagnostics v_surat = row_count;
    delete from nomor_surat_counter;
    get diagnostics v_counter = row_count;
    return format('Reset semua: %s surat dan %s counter dihapus', v_surat, v_counter);
end;
$$;

revoke execute on function public.reset_nomor_kode_surat(text, bigint) from public, anon, authenticated;
revoke execute on function public.reset_semua_nomor() from public, anon, authenticated;

-- Contoh pakai:
--   select reset_nomor_kode_surat('KP.03.02');   -- satu kode surat, semua periode
--   select reset_semua_nomor();                  -- semuanya
