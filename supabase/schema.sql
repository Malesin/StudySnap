-- ============================================================
-- StudySnap — skema database untuk login & sign up (Supabase)
-- Cara pakai: buka dashboard Supabase > SQL Editor > New query,
-- tempel seluruh isi file ini, lalu klik Run. Cukup sekali.
--
-- Hasilnya:
--   * Tabel public.profiles (id, full_name, email, timestamps)
--   * Trigger: setiap akun baru yang daftar otomatis dibuatkan
--     baris profiles dari nama lengkap yang diisi di aplikasi,
--     bahkan sebelum email dikonfirmasi.
--   * Row Level Security: pengguna hanya bisa melihat/mengubah
--     profil miliknya sendiri.
-- Akun login-nya sendiri disimpan Supabase Auth di auth.users
-- (dashboard > Authentication > Users), password ter-hash aman
-- dan tidak pernah disimpan sebagai teks biasa.
-- ============================================================

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  email text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Pengguna yang login boleh membaca profilnya sendiri.
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
  on public.profiles
  for select
  to authenticated
  using (auth.uid() = id);

-- Pengguna yang login boleh membuat profilnya sendiri.
drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles
  for insert
  to authenticated
  with check (auth.uid() = id);

-- Pengguna yang login boleh memperbarui profilnya sendiri.
drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

grant select, insert, update on public.profiles to authenticated;

-- Buat baris profiles otomatis setiap ada akun baru terdaftar.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    new.email
  )
  on conflict (id) do update
    set full_name = coalesce(excluded.full_name, public.profiles.full_name),
        email = excluded.email,
        updated_at = now();
  return new;
end;
$$;

-- Fungsi trigger tidak perlu bisa dipanggil langsung lewat API.
revoke execute on function public.handle_new_user()
  from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();

-- ============================================================
-- Data pembelajaran (courses, flashcards, quiz, tryout, profil
-- belajar) disimpan sebagai satu dokumen JSONB per pengguna.
-- Aplikasi tetap offline-first: data lokal di perangkat adalah
-- sumber utama, tabel ini salinan cloud untuk sinkron antar
-- perangkat dengan strategi last-write-wins (updated_at).
-- ============================================================

create table if not exists public.study_data (
  user_id uuid primary key references auth.users (id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.study_data enable row level security;

drop policy if exists "study_data_select_own" on public.study_data;
create policy "study_data_select_own"
  on public.study_data
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "study_data_insert_own" on public.study_data;
create policy "study_data_insert_own"
  on public.study_data
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "study_data_update_own" on public.study_data;
create policy "study_data_update_own"
  on public.study_data
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

grant select, insert, update on public.study_data to authenticated;
