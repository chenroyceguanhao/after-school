-- AfterSchool database schema. Run in Supabase SQL Editor on a fresh project.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null default 'Student' check(char_length(display_name) between 1 and 32),
 username text unique, bio text not null default '' check(char_length(bio)<=180),
 role text not null default 'student' check(role in ('admin','student')),
 created_at timestamptz not null default now()
);
-- Serialize signup-trigger executions to ensure only one first admin, even with simultaneous signups.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=''
as $$
declare assigned_role text; chosen_name text; chosen_username text;
begin
 perform pg_advisory_xact_lock(81726351);
 if not exists(select 1 from public.profiles) then assigned_role:='admin'; else assigned_role:='student'; end if;
 chosen_name:=coalesce(nullif(trim(new.raw_user_meta_data->>'display_name'),''),split_part(new.email,'@',1),'Student');
 chosen_username:=lower(regexp_replace(chosen_name,'[^a-zA-Z0-9]+','','g'));
 if chosen_username='' then chosen_username:='student'; end if;
 chosen_username:=left(chosen_username,18)||'_'||left(replace(new.id::text,'-',''),6);
 insert into public.profiles(id,display_name,username,role) values(new.id,left(chosen_name,32),chosen_username,assigned_role);
 return new;
end; $$;
drop trigger if exists on_auth_user_created_afterschool on auth.users;
create trigger on_auth_user_created_afterschool after insert on auth.users for each row execute procedure public.handle_new_user();

create table if not exists public.posts(
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(title) between 1 and 120), body text not null check(char_length(body) between 1 and 2000),
 subject text not null check(subject in('Mathematics','Science','English','Humanities','Languages','Other')),
 image_path text, created_at timestamptz not null default now()
);
create index if not exists posts_created_at_idx on public.posts(created_at desc);
create index if not exists posts_subject_idx on public.posts(subject);
create table if not exists public.likes(
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(post_id,user_id)
);
create table if not exists public.reactions(
 id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 emoji text not null check(emoji in('❤️','👏','💡','🔥')), created_at timestamptz not null default now(),
 unique(post_id,user_id,emoji)
);
create table if not exists public.comments(
 id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 1000), created_at timestamptz not null default now()
);
create index if not exists comments_post_created_idx on public.comments(post_id,created_at);
create table if not exists public.saved_posts(
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(post_id,user_id)
);
create table if not exists public.notifications(
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 actor_id uuid not null references public.profiles(id) on delete cascade, post_id uuid references public.posts(id) on delete cascade,
 type text not null check(type in('mention')), read_at timestamptz, created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.likes enable row level security;
alter table public.reactions enable row level security;
alter table public.comments enable row level security;
alter table public.saved_posts enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "Profiles visible to signed in users" on public.profiles;
create policy "Profiles visible to signed in users" on public.profiles for select to authenticated using(true);
drop policy if exists "Users edit own profile" on public.profiles;
create policy "Users edit own profile" on public.profiles for update to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
revoke insert,delete on public.profiles from anon,authenticated;
grant select on public.profiles to authenticated;
grant update(display_name,bio) on public.profiles to authenticated;

drop policy if exists "Signed in users view posts" on public.posts;
create policy "Signed in users view posts" on public.posts for select to authenticated using(true);
drop policy if exists "Users create own posts" on public.posts;
create policy "Users create own posts" on public.posts for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Owners update posts" on public.posts;
create policy "Owners update posts" on public.posts for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists "Owners delete posts" on public.posts;
create policy "Owners delete posts" on public.posts for delete to authenticated using(user_id=(select auth.uid()));

do $$
declare t text;
begin
 foreach t in array array['likes','reactions','comments','saved_posts'] loop
  execute format('drop policy if exists %I on public.%I','Community read '||t,t);
  execute format('create policy %I on public.%I for select to authenticated using(true)','Community read '||t,t);
  execute format('drop policy if exists %I on public.%I','Users add own '||t,t);
  execute format('create policy %I on public.%I for insert to authenticated with check(user_id=(select auth.uid()))','Users add own '||t,t);
  execute format('drop policy if exists %I on public.%I','Users remove own '||t,t);
  execute format('create policy %I on public.%I for delete to authenticated using(user_id=(select auth.uid()))','Users remove own '||t,t);
 end loop;
end $$;
drop policy if exists "Users read own notifications" on public.notifications;
create policy "Users read own notifications" on public.notifications for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists "Users mark own notifications read" on public.notifications;
create policy "Users mark own notifications read" on public.notifications for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists "Signed in users create mention notifications" on public.notifications;
create policy "Signed in users create mention notifications" on public.notifications for insert to authenticated with check(actor_id=(select auth.uid()));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('study-materials','study-materials',false,10485760,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=10485760,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Signed in users view study materials" on storage.objects;
create policy "Signed in users view study materials" on storage.objects for select to authenticated using(bucket_id='study-materials');
drop policy if exists "Users upload their own study materials" on storage.objects;
create policy "Users upload their own study materials" on storage.objects for insert to authenticated with check(bucket_id='study-materials' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Users delete their own study materials" on storage.objects;
create policy "Users delete their own study materials" on storage.objects for delete to authenticated using(bucket_id='study-materials' and (storage.foldername(name))[1]=(select auth.uid())::text);

grant select,insert,update,delete on public.posts,public.likes,public.reactions,public.comments,public.saved_posts,public.notifications to authenticated;
