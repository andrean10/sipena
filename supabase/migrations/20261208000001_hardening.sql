-- Perketat akses + perbaiki penomoran. Production TIDAK diubah oleh file ini sampai dijalankan manual di sana.
-- Cek dulu di production sebelum menerapkan (constraint baru bisa gagal kalau data lama melanggar):
--   select kode_surat_id, periode_id, nomor_urut, count(*) from surat group by 1,2,3 having count(*) > 1;
--   select id, nip from pegawai where nip !~ '^[0-9]{18}$';
--   select id from surat where length(btrim(hal)) = 0;

-- ---------- 1. Tutup akses langsung ----------
drop policy if exists "CRUD Kode Surat" on public.kode_surat;
drop policy if exists "CRUD Pegawai" on public.pegawai;
drop policy if exists "CRUD Periode" on public.periode;
drop policy if exists "CRUD Surat" on public.surat;
drop policy if exists "public can read pegawai" on public.pegawai;

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;

-- ---------- 2. Constraint & validasi ----------
alter table public.surat add constraint uniq_surat_nomor unique (kode_surat_id, periode_id, nomor_urut);
alter table public.surat add constraint chk_surat_hal_tidak_kosong check (length(btrim(hal)) > 0);
alter table public.pegawai add constraint chk_pegawai_nip_format check (nip ~ '^[0-9]{18}$');
drop index if exists public.idx_kode_surat_kode;  -- dobel dengan unique kode_surat_kode_key
drop index if exists public.idx_pegawai_nip;      -- dobel dengan unique pegawai_nip_key

-- ---------- 3. Tabel pendukung verifikasi kata kunci ----------
create table public.percobaan_kata_kunci (
    id bigint generated always as identity primary key,
    ip text not null,
    waktu timestamptz not null default now()
);
create index idx_percobaan_ip_waktu on public.percobaan_kata_kunci (ip, waktu);
alter table public.percobaan_kata_kunci enable row level security;
comment on table public.percobaan_kata_kunci is 'Log percobaan kata kunci GAGAL, dipakai untuk membatasi tebak-tebakan';

create table public.tiket_verifikasi (
    id uuid primary key default gen_random_uuid(),
    dibuat timestamptz not null default now(),
    kadaluarsa timestamptz not null,
    dipakai boolean not null default false
);
alter table public.tiket_verifikasi enable row level security;
comment on table public.tiket_verifikasi is 'Tiket sekali pakai hasil verifikasi kata kunci yang benar (berlaku 15 menit)';

-- ---------- 4. Fungsi ----------
drop function if exists public.ambil_nomor_surat(bigint, bigint, varchar);
drop function if exists public.verifikasi_kode_unik(text);
drop function if exists public.get_riwayat_surat(bigint, text, integer, integer);
drop function if exists public.tanggal_efektif_surat(date);

-- Tanggal surat: Sabtu/Minggu digeser ke Senin (aturan lama dipertahankan). Zona waktu WIB.
create function public.tanggal_efektif_surat(p_tanggal date default ((now() at time zone 'Asia/Jakarta')::date))
    returns date
    language sql stable
    set search_path to 'public'
as $$
    select case extract(dow from p_tanggal)::int
        when 6 then p_tanggal + 2
        when 0 then p_tanggal + 1
        else p_tanggal
    end;
$$;

-- Satu-satunya tempat format nomor dirakit; ganti format di sini saja.
create function public.format_nomor_surat(p_kode text, p_urut integer)
    returns text
    language sql immutable
    set search_path to 'public'
as $$ select p_kode || '-' || p_urut::text; $$;

create function public.ip_klien()
    returns text
    language plpgsql stable
    set search_path to 'public'
as $$
declare
    v_hdr text;
    v_ip text;
begin
    v_hdr := nullif(current_setting('request.headers', true), '');
    if v_hdr is null then
        return 'tidak-diketahui';
    end if;
    v_ip := trim(split_part(coalesce((v_hdr::json) ->> 'x-forwarded-for', ''), ',', 1));
    return coalesce(nullif(v_ip, ''), 'tidak-diketahui');
end;
$$;

-- Verifikasi kata kunci. Benar -> tiket (uuid). Salah -> null (dan dicatat). Terlalu sering salah -> error.
create function public.verifikasi_kode_unik(p_kode text)
    returns uuid
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_ip text := ip_klien();
    v_cocok boolean;
    v_tiket uuid;
    c_batas_ip constant integer := 15;      -- gagal per IP
    c_batas_global constant integer := 100; -- gagal seluruh pengguna
    c_jendela constant interval := interval '15 minutes';
begin
    delete from percobaan_kata_kunci where waktu < now() - interval '1 day';
    delete from tiket_verifikasi where kadaluarsa < now() - interval '1 day';

    if (select count(*) from percobaan_kata_kunci where ip = v_ip and waktu > now() - c_jendela) >= c_batas_ip
       or (select count(*) from percobaan_kata_kunci where waktu > now() - c_jendela) >= c_batas_global then
        raise exception 'Terlalu banyak percobaan gagal. Coba lagi dalam beberapa menit.';
    end if;

    select exists (
        select 1 from kata_kunci_verifikasi
        where aktif = true
          and kode_unik_hash = crypt(coalesce(p_kode, ''), kode_unik_hash)
    ) into v_cocok;

    if not v_cocok then
        insert into percobaan_kata_kunci (ip) values (v_ip);
        return null;
    end if;

    insert into tiket_verifikasi (kadaluarsa) values (now() + interval '15 minutes') returning id into v_tiket;
    return v_tiket;
end;
$$;

-- Inti penomoran (tidak dibuka ke publik). Tanggal dikirim sebagai argumen supaya bisa diuji lintas tahun.
create function public.proses_ambil_nomor(p_tanggal date, p_kode_surat_id bigint, p_pegawai_id bigint, p_hal text)
    returns table(out_nomor_lengkap varchar, out_nomor_urut integer, out_periode_id bigint, out_tanggal_surat date)
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_periode_id bigint;
    v_kode varchar;
    v_nomor_baru integer;
    v_nomor_lengkap varchar;
    v_hal text := btrim(coalesce(p_hal, ''));
    v_tahun integer := extract(year from p_tanggal)::integer;
begin
    if v_hal = '' then
        raise exception 'Hal surat wajib diisi';
    end if;

    select id into v_periode_id from periode where p_tanggal between tanggal_mulai and tanggal_selesai limit 1;

    -- Periode tahun kalender dibuat otomatis kalau belum ada (reset nomor tiap 1 Januari)
    if v_periode_id is null then
        insert into periode (nama_periode, tanggal_mulai, tanggal_selesai)
        values (v_tahun::text, make_date(v_tahun, 1, 1), make_date(v_tahun, 12, 31))
        on conflict do nothing;

        select id into v_periode_id from periode where p_tanggal between tanggal_mulai and tanggal_selesai limit 1;

        if v_periode_id is null then
            raise exception 'Tidak ada periode untuk tanggal % dan periode otomatis tidak dapat dibuat', p_tanggal;
        end if;
    end if;

    select kode into v_kode from kode_surat where id = p_kode_surat_id and aktif = true;
    if v_kode is null then
        raise exception 'Kode surat tidak ditemukan atau tidak aktif';
    end if;

    if not exists (select 1 from pegawai where id = p_pegawai_id and aktif = true) then
        raise exception 'Pegawai tidak ditemukan atau tidak aktif';
    end if;

    insert into nomor_surat_counter (kode_surat_id, periode_id, nomor_terakhir)
    values (p_kode_surat_id, v_periode_id, 0)
    on conflict (kode_surat_id, periode_id) do nothing;

    update nomor_surat_counter
    set nomor_terakhir = nomor_terakhir + 1
    where kode_surat_id = p_kode_surat_id and periode_id = v_periode_id
    returning nomor_terakhir into v_nomor_baru;

    v_nomor_lengkap := format_nomor_surat(v_kode, v_nomor_baru);

    insert into surat (nomor_lengkap, kode_surat_id, periode_id, nomor_urut, pegawai_id, hal, tanggal_surat)
    values (v_nomor_lengkap, p_kode_surat_id, v_periode_id, v_nomor_baru, p_pegawai_id, v_hal, p_tanggal);

    return query select v_nomor_lengkap, v_nomor_baru, v_periode_id, p_tanggal;
end;
$$;

-- Dipanggil browser. Wajib membawa tiket hasil verifikasi kata kunci (sekali pakai).
create function public.ambil_nomor_surat(p_kode_surat_id bigint, p_pegawai_id bigint, p_hal varchar, p_tiket uuid)
    returns table(out_nomor_lengkap varchar, out_nomor_urut integer, out_periode_id bigint, out_tanggal_surat date)
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_id uuid;
begin
    update tiket_verifikasi set dipakai = true
    where id = p_tiket and dipakai = false and kadaluarsa > now()
    returning id into v_id;

    if v_id is null then
        raise exception 'Verifikasi kata kunci kedaluwarsa atau tidak valid. Silakan verifikasi ulang.';
    end if;

    return query select * from proses_ambil_nomor(tanggal_efektif_surat(), p_kode_surat_id, p_pegawai_id, p_hal);
end;
$$;

create function public.get_riwayat_surat(p_pegawai_id bigint, p_tiket uuid, p_page integer default 1, p_page_size integer default 10)
    returns table(id bigint, nomor_lengkap varchar, hal varchar, tanggal_surat date, tanggal_pengambilan timestamptz, kode_klasifikasi varchar, nama_klasifikasi varchar, total_count bigint)
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_offset int;
    v_size int := least(greatest(coalesce(p_page_size, 10), 1), 50);
begin
    if not exists (select 1 from tiket_verifikasi t where t.id = p_tiket and t.dipakai = false and t.kadaluarsa > now()) then
        raise exception 'Verifikasi kata kunci kedaluwarsa atau tidak valid. Silakan verifikasi ulang.';
    end if;

    v_offset := greatest(coalesce(p_page, 1) - 1, 0) * v_size;

    return query
    select s.id, s.nomor_lengkap::varchar, s.hal::varchar, s.tanggal_surat, s.tanggal_pengambilan,
           k.kode::varchar, k.nama::varchar, count(*) over()::bigint
    from surat s
    join kode_surat k on k.id = s.kode_surat_id
    where s.pegawai_id = p_pegawai_id
    order by s.tanggal_pengambilan desc
    limit v_size offset v_offset;
end;
$$;

create function public.daftar_klasifikasi()
    returns table(id bigint, kode varchar, nama varchar)
    language sql stable security definer
    set search_path to 'public'
as $$ select k.id, k.kode, k.nama from kode_surat k where k.aktif order by k.kode; $$;

create function public.cari_pegawai(p_nip text)
    returns table(id bigint, nip varchar, nama varchar)
    language sql stable security definer
    set search_path to 'public'
as $$ select p.id, p.nip, p.nama from pegawai p where p.aktif and p_nip ~ '^[0-9]{18}$' and p.nip = p_nip; $$;

-- ---------- 5. Hanya fungsi ini yang boleh dipanggil dari browser ----------
grant execute on function public.daftar_klasifikasi() to anon, authenticated;
grant execute on function public.cari_pegawai(text) to anon, authenticated;
grant execute on function public.verifikasi_kode_unik(text) to anon, authenticated;
grant execute on function public.ambil_nomor_surat(bigint, bigint, varchar, uuid) to anon, authenticated;
grant execute on function public.get_riwayat_surat(bigint, uuid, integer, integer) to anon, authenticated;
