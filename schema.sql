-- ============================================================
-- MY DAY — Personal Life Tracker
-- Complete Supabase PostgreSQL Schema + Row Level Security (RLS)
-- Run this in your Supabase SQL Editor
-- ============================================================

-- Enable UUID extension
create extension if not exists "uuid-ossp";

-- 1. PROFILES
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  language text not null default 'ar' check (language in ('ar', 'en')),
  wake_time text not null default '05:30',
  daily_quran_goal_thumn integer not null default 1 check (daily_quran_goal_thumn > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
create policy "Users can view own profile" on public.profiles for select using (auth.uid() = id);
create policy "Users can insert own profile" on public.profiles for insert with check (auth.uid() = id);
create policy "Users can update own profile" on public.profiles for update using (auth.uid() = id);

-- Automatically create profile on signup
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)));
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 2. HABITS
create table if not exists public.habits (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  category text not null check (category in ('islamic', 'academic', 'physical', 'discipline')),
  frequency_type text not null default 'daily' check (frequency_type in ('daily', 'weekdays')),
  weekdays integer[] not null default '{0,1,2,3,4,5,6}', -- 0=Sun..6=Sat
  notes text default '',
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists idx_habits_user on public.habits(user_id);
alter table public.habits enable row level security;
create policy "Users manage own habits" on public.habits for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 3. HABIT COMPLETIONS
create table if not exists public.habit_completions (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  habit_id uuid not null references public.habits(id) on delete cascade,
  completed_date date not null default current_date,
  note text default '',
  created_at timestamptz not null default now(),
  unique (habit_id, completed_date)
);

create index if not exists idx_habit_completions_user_date on public.habit_completions(user_id, completed_date);
alter table public.habit_completions enable row level security;
create policy "Users manage own habit completions" on public.habit_completions for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 4. ROUTINES (Morning, Before School, After School, Evening, Before Sleep)
create table if not exists public.routines (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  slug text not null check (slug in ('morning', 'before_school', 'after_school', 'evening', 'before_sleep')),
  title_ar text not null,
  title_en text not null,
  hint_ar text default '',
  sort_order integer not null default 0,
  unique (user_id, slug)
);

alter table public.routines enable row level security;
create policy "Users manage own routines" on public.routines for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 5. ROUTINE ITEMS
create table if not exists public.routine_items (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  routine_id uuid not null references public.routines(id) on delete cascade,
  title text not null,
  sort_order integer not null default 0,
  last_completed_date date
);

create index if not exists idx_routine_items_routine on public.routine_items(routine_id);
alter table public.routine_items enable row level security;
create policy "Users manage own routine items" on public.routine_items for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 6. SUBJECTS
create table if not exists public.subjects (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name_ar text not null,
  name_en text not null,
  color text not null default '#60A5FA',
  needs_attention boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.subjects enable row level security;
create policy "Users manage own subjects" on public.subjects for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 7. STUDY SESSIONS
create table if not exists public.study_sessions (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  session_date date not null default current_date,
  duration_minutes integer not null check (duration_minutes > 0),
  topic text not null,
  notes text default '',
  created_at timestamptz not null default now()
);

create index if not exists idx_study_sessions_user_date on public.study_sessions(user_id, session_date);
alter table public.study_sessions enable row level security;
create policy "Users manage own study sessions" on public.study_sessions for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 8. EXAMS & GRADES
create table if not exists public.exams (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  title text not null,
  exam_date date not null,
  grade numeric(5,2),
  max_grade numeric(5,2) not null default 20,
  notes text default '',
  created_at timestamptz not null default now()
);

alter table public.exams enable row level security;
create policy "Users manage own exams" on public.exams for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 9. QURAN PROGRESS (baseline + new memorization)
create table if not exists public.quran_progress (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  surah_name text not null,
  hizb integer not null check (hizb between 1 and 60),
  thumn integer not null check (thumn between 1 and 8),
  quality text not null check (quality in ('excellent', 'good', 'needs_revision')),
  entry_date date not null default current_date,
  notes text default '',
  created_at timestamptz not null default now()
);

create index if not exists idx_quran_progress_user_date on public.quran_progress(user_id, entry_date);
alter table public.quran_progress enable row level security;
create policy "Users manage own quran progress" on public.quran_progress for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 10. QURAN REVISIONS
create table if not exists public.quran_revisions (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  surah_name text not null,
  hizb integer not null check (hizb between 1 and 60),
  quality text not null check (quality in ('excellent', 'good', 'needs_revision')),
  revision_date date not null default current_date,
  notes text default '',
  created_at timestamptz not null default now()
);

alter table public.quran_revisions enable row level security;
create policy "Users manage own quran revisions" on public.quran_revisions for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 11. WORKOUTS
create table if not exists public.workouts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  planned_weekday integer not null check (planned_weekday between 0 and 6),
  scheduled_date date,
  status text not null default 'planned' check (status in ('planned', 'completed', 'skipped', 'rescheduled')),
  notes text default '',
  created_at timestamptz not null default now()
);

alter table public.workouts enable row level security;
create policy "Users manage own workouts" on public.workouts for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 12. WORKOUT EXERCISES
create table if not exists public.workout_exercises (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  workout_id uuid not null references public.workouts(id) on delete cascade,
  name text not null,
  sets integer not null default 3,
  reps text not null default '10-12',
  is_completed boolean not null default false,
  progression_note text default '',
  sort_order integer not null default 0
);

alter table public.workout_exercises enable row level security;
create policy "Users manage own workout exercises" on public.workout_exercises for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 13. UNEXPECTED TASKS
create table if not exists public.unexpected_tasks (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  priority text not null default 'normal' check (priority in ('important', 'normal', 'optional')),
  due_date date not null default current_date,
  is_completed boolean not null default false,
  notes text default '',
  created_at timestamptz not null default now()
);

alter table public.unexpected_tasks enable row level security;
create policy "Users manage own unexpected tasks" on public.unexpected_tasks for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 14. WEEKLY REVIEWS
create table if not exists public.weekly_reviews (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  week_start date not null,
  accomplished text default '',
  struggled_with text default '',
  easiest_habits text default '',
  neglected_habits text default '',
  improve_next_week text default '',
  summary_snapshot jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (user_id, week_start)
);

alter table public.weekly_reviews enable row level security;
create policy "Users manage own weekly reviews" on public.weekly_reviews for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 15. SLEEP LOGS
create table if not exists public.sleep_logs (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  log_date date not null default current_date,
  hours numeric(3,1) not null check (hours between 0 and 24),
  quality text not null default 'good' check (quality in ('excellent', 'good', 'fair', 'poor')),
  notes text default '',
  unique (user_id, log_date)
);

alter table public.sleep_logs enable row level security;
create policy "Users manage own sleep logs" on public.sleep_logs for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 16. SCHOOL COMMITMENTS (Calendar fixed occupied slots)
create table if not exists public.school_commitments (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references auth.users(id) on delete cascade,
  weekday integer not null check (weekday between 0 and 6), -- 0=Sun..6=Sat
  start_time time not null,
  end_time time not null,
  label text not null default 'المدرسة',
  notes text default ''
);

alter table public.school_commitments enable row level security;
create policy "Users manage own school commitments" on public.school_commitments for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 17. USER APP STATE (Atomic auto-sync mirror with strict RLS & conflict timestamp)
create table if not exists public.user_app_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  sync_version bigint not null default 1 check (sync_version > 0),
  updated_at timestamptz not null default now()
);

alter table public.user_app_state enable row level security;
create policy "Users manage own app state" on public.user_app_state
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Auto-update updated_at trigger
create or replace function public.touch_updated_at()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

drop trigger if exists trg_user_app_state_updated on public.user_app_state;
create trigger trg_user_app_state_updated
  before update on public.user_app_state
  for each row execute function public.touch_updated_at();
