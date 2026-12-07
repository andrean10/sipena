-- Skema awal SIPENA, disalin dari database production (Supabase self-hosted di VPS).
-- Isinya SAMA dengan production, termasuk policy RLS yang longgar. Perbaikannya ada di migrasi terpisah.
-- Perbedaan dari dump asli: pg_trgm dipasang di schema `extensions` (konvensi Supabase cloud).

create extension if not exists pg_trgm with schema extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------- Tabel ----------
create table public.kode_surat (
    id bigint generated always as identity primary key,
    kode varchar(20) not null unique,
    nama varchar(150) not null,
    aktif boolean not null default true,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);
comment on table public.kode_surat is 'Master kode klasifikasi surat (kode + nama)';

create table public.pegawai (
    id bigint generated always as identity primary key,
    nip varchar(18) not null unique,
    nama varchar(100) not null,
    jabatan varchar(100),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    aktif boolean not null default true
);
comment on table public.pegawai is 'Data pegawai untuk verifikasi NIP konseptor surat';
comment on column public.pegawai.nip is 'NIP pegawai, 18 digit, disimpan sebagai varchar';

create table public.periode (
    id bigint generated always as identity primary key,
    nama_periode varchar(50) not null,
    tanggal_mulai date not null,
    tanggal_selesai date not null,
    aktif boolean not null default true,
    created_at timestamptz not null default now(),
    constraint chk_tanggal_valid check (tanggal_selesai >= tanggal_mulai),
    constraint no_overlap_periode exclude using gist (daterange(tanggal_mulai, tanggal_selesai, '[]') with &&)
);
comment on table public.periode is 'Rentang periode reset nomor surat (misal per semester)';

create table public.kata_kunci_verifikasi (
    id bigint generated always as identity primary key,
    kode_unik_hash text not null,
    aktif boolean not null default true,
    updated_at timestamptz not null default now()
);
comment on table public.kata_kunci_verifikasi is 'Kode unik instansi untuk verifikasi sebelum nomor surat di-generate. Disimpan dalam bentuk hash (pgcrypto), verifikasi lewat function verifikasi_kode_unik';

create table public.nomor_surat_counter (
    id bigint generated always as identity primary key,
    kode_surat_id bigint not null references public.kode_surat(id),
    periode_id bigint not null references public.periode(id),
    nomor_terakhir integer not null default 0,
    updated_at timestamptz not null default now(),
    constraint uniq_counter unique (kode_surat_id, periode_id)
);
comment on table public.nomor_surat_counter is 'Counter nomor urut terakhir per kode surat per periode. Baris baru otomatis mulai dari 1 saat periode baru dimulai';

create table public.surat (
    id bigint generated always as identity primary key,
    nomor_lengkap varchar(50) not null,
    kode_surat_id bigint not null references public.kode_surat(id),
    periode_id bigint not null references public.periode(id),
    nomor_urut integer not null,
    pegawai_id bigint not null references public.pegawai(id),
    hal text not null,
    tanggal_surat date not null default current_date,
    tanggal_pengambilan timestamptz not null default now()
);
comment on table public.surat is 'Riwayat nomor surat yang sudah diambil pegawai';

-- ---------- Index ----------
create index idx_kode_surat_kode on public.kode_surat using btree (kode);
create index idx_kode_surat_kode_trgm on public.kode_surat using gin (kode extensions.gin_trgm_ops);
create index idx_kode_surat_nama on public.kode_surat using gin (to_tsvector('simple'::regconfig, (nama)::text));
create index idx_kode_surat_nama_trgm on public.kode_surat using gin (nama extensions.gin_trgm_ops);
create index idx_pegawai_nip on public.pegawai using btree (nip);
create index idx_periode_tanggal on public.periode using btree (tanggal_mulai, tanggal_selesai);
create index idx_surat_kode_surat on public.surat using btree (kode_surat_id);
create index idx_surat_pegawai on public.surat using btree (pegawai_id);
create index idx_surat_periode on public.surat using btree (periode_id);
create index idx_surat_tanggal on public.surat using btree (tanggal_pengambilan);
create index idx_surat_tanggal_surat on public.surat using btree (tanggal_surat);

-- ---------- Fungsi ----------
create function public.set_updated_at() returns trigger
    language plpgsql
    set search_path to 'public'
as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

create trigger trg_counter_updated_at before update on public.nomor_surat_counter for each row execute function public.set_updated_at();
create trigger trg_kata_kunci_updated_at before update on public.kata_kunci_verifikasi for each row execute function public.set_updated_at();
create trigger trg_kode_surat_updated_at before update on public.kode_surat for each row execute function public.set_updated_at();
create trigger trg_pegawai_updated_at before update on public.pegawai for each row execute function public.set_updated_at();

create function public.tanggal_efektif_surat(p_tanggal date default current_date) returns date
    language sql immutable
as $$
    select case extract(dow from p_tanggal)::int
        when 6 then p_tanggal + 2   -- Sabtu -> geser +2 hari ke Senin
        when 0 then p_tanggal + 1   -- Minggu -> geser +1 hari ke Senin
        else p_tanggal              -- Senin-Jumat -> tetap
    end;
$$;
comment on function public.tanggal_efektif_surat(date) is 'Menghitung tanggal resmi surat: kalau tanggal input jatuh di Sabtu/Minggu, digeser otomatis ke hari Senin berikutnya';

create function public.verifikasi_kode_unik(p_kode text) returns boolean
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
begin
    return exists (
        select 1
        from kata_kunci_verifikasi
        where aktif = true
          and kode_unik_hash = crypt(p_kode, kode_unik_hash)
    );
end;
$$;
comment on function public.verifikasi_kode_unik(text) is 'Verifikasi kata kunci internal instansi. Hash tidak pernah dikirim ke client, hanya balikan true/false';

create function public.ambil_nomor_surat(p_kode_surat_id bigint, p_pegawai_id bigint, p_hal varchar)
    returns table(out_nomor_lengkap varchar, out_nomor_urut integer, out_periode_id bigint, out_tanggal_surat date)
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_periode_id bigint;
    v_kode varchar;
    v_nomor_baru integer;
    v_nomor_lengkap varchar;
    v_tanggal_efektif date;
begin
    v_tanggal_efektif := tanggal_efektif_surat();

    select id into v_periode_id
    from periode
    where v_tanggal_efektif between tanggal_mulai and tanggal_selesai
    limit 1;

    if v_periode_id is null then
        raise exception 'Tidak ada periode aktif untuk tanggal %', v_tanggal_efektif;
    end if;

    select kode into v_kode from kode_surat where id = p_kode_surat_id and aktif = true;

    if v_kode is null then
        raise exception 'Kode surat tidak ditemukan atau tidak aktif';
    end if;

    if not exists (select 1 from pegawai where id = p_pegawai_id) then
        raise exception 'Pegawai tidak ditemukan';
    end if;

    insert into nomor_surat_counter (kode_surat_id, periode_id, nomor_terakhir)
    values (p_kode_surat_id, v_periode_id, 0)
    on conflict (kode_surat_id, periode_id) do nothing;

    update nomor_surat_counter
    set nomor_terakhir = nomor_terakhir + 1
    where kode_surat_id = p_kode_surat_id
      and periode_id = v_periode_id
    returning nomor_terakhir into v_nomor_baru;

    v_nomor_lengkap := v_kode || '-' || v_nomor_baru;

    insert into surat (nomor_lengkap, kode_surat_id, periode_id, nomor_urut, pegawai_id, hal, tanggal_surat)
    values (v_nomor_lengkap, p_kode_surat_id, v_periode_id, v_nomor_baru, p_pegawai_id, p_hal, v_tanggal_efektif);

    return query select v_nomor_lengkap, v_nomor_baru, v_periode_id, v_tanggal_efektif;
end;
$$;
comment on function public.ambil_nomor_surat(bigint, bigint, varchar) is 'Ambil & generate nomor surat baru secara atomik (aman race condition), tanggal surat otomatis digeser ke Senin kalau diambil di Sabtu/Minggu';

create function public.get_riwayat_surat(p_pegawai_id bigint, p_kode_unik text, p_page integer default 1, p_page_size integer default 10)
    returns table(id bigint, nomor_lengkap varchar, hal varchar, tanggal_surat date, tanggal_pengambilan timestamptz, kode_klasifikasi varchar, nama_klasifikasi varchar, total_count bigint)
    language plpgsql security definer
    set search_path to 'public', 'extensions'
as $$
declare
    v_offset int;
begin
    if not verifikasi_kode_unik(p_kode_unik) then
        raise exception 'Kata kunci tidak sesuai';
    end if;

    v_offset := greatest(p_page - 1, 0) * p_page_size;

    return query
    select
        s.id,
        s.nomor_lengkap::varchar,
        s.hal::varchar,
        s.tanggal_surat,
        s.tanggal_pengambilan,
        k.kode::varchar,
        k.nama::varchar,
        count(*) over()::bigint as total_count
    from surat s
    join kode_surat k on k.id = s.kode_surat_id
    where s.pegawai_id = p_pegawai_id
    order by s.tanggal_pengambilan desc
    limit p_page_size
    offset v_offset;
end;
$$;

-- ---------- RLS (SAMA seperti production; sengaja belum diperketat) ----------
alter table public.kata_kunci_verifikasi enable row level security;
alter table public.kode_surat enable row level security;
alter table public.nomor_surat_counter enable row level security;
alter table public.pegawai enable row level security;
alter table public.periode enable row level security;
alter table public.surat enable row level security;

create policy "CRUD Kode Surat" on public.kode_surat using (true);
create policy "CRUD Pegawai" on public.pegawai using (true);
create policy "CRUD Periode" on public.periode using (true);
create policy "CRUD Surat" on public.surat using (true);
create policy "public can read pegawai" on public.pegawai for select using (true);
