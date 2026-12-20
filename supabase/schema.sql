-- شجرتنا — قاعدة البيانات كاملة لعائلة جديدة.
-- شغّله مرة واحدة في مشروع Supabase جديد وفاضي: SQL Editor ← الصق الملف كاملًا ← Run.
-- قبل التشغيل: غيّر CHANGE_ME@example.com (في دالة claim_admin) إلى إيميل مدير العائلة.
-- مأخوذ من قاعدة بيانات «السليم» الحالية (بدون بيانات الأشخاص).

create schema if not exists private;
grant usage on schema private to anon, authenticated;
set check_function_bodies = off;

-- ===== used by table defaults, so it comes first
CREATE OR REPLACE FUNCTION private.my_email()
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select lower(coalesce(auth.jwt() ->> 'email', ''))
$function$;

-- ===== tables
create table public.persons (
  id bigint generated always as identity not null,
  first_name text not null,
  father_id bigint,
  gender character(1) default 'm'::bpchar not null,
  birth_year integer,
  death_year integer,
  visibility text default 'public'::text not null,
  phone text,
  notes text,
  created_by_name text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  is_dead boolean default false not null,
  photo_path text,
  mother_marriage_id bigint,
  bio text,
  occupation text,
  constraint persons_pkey PRIMARY KEY (id),
  constraint persons_bio_check CHECK (((bio IS NULL) OR (char_length(bio) <= 4000))),
  constraint persons_birth_year_check CHECK (((birth_year >= 1600) AND (birth_year <= 2100))),
  constraint persons_death_year_check CHECK (((death_year >= 1600) AND (death_year <= 2100))),
  constraint persons_first_name_check CHECK (((char_length(btrim(first_name)) >= 1) AND (char_length(btrim(first_name)) <= 40))),
  constraint persons_gender_check CHECK ((gender = ANY (ARRAY['m'::bpchar, 'f'::bpchar]))),
  constraint persons_notes_check CHECK (((notes IS NULL) OR (char_length(notes) <= 1000))),
  constraint persons_occupation_check CHECK (((occupation IS NULL) OR ((char_length(btrim(occupation)) >= 1) AND (char_length(btrim(occupation)) <= 60)))),
  constraint persons_phone_check CHECK (((phone IS NULL) OR (char_length(phone) <= 20))),
  constraint persons_photo_path_check CHECK (((photo_path IS NULL) OR (photo_path ~ '^people/[A-Za-z0-9_.-]+\.jpg$'::text))),
  constraint persons_visibility_check CHECK ((visibility = ANY (ARRAY['public'::text, 'staff'::text])))
);

create table public.marriages (
  id bigint generated always as identity not null,
  husband_id bigint not null,
  wife_person_id bigint,
  wife_name text,
  wife_family text,
  wife_order smallint default 1 not null,
  status text default 'married'::text not null,
  notes text,
  created_by_name text,
  created_at timestamp with time zone default now() not null,
  constraint marriages_pkey PRIMARY KEY (id),
  constraint marriages_check CHECK (((wife_person_id IS NOT NULL) OR (wife_name IS NOT NULL))),
  constraint marriages_notes_check CHECK (((notes IS NULL) OR (char_length(notes) <= 500))),
  constraint marriages_status_check CHECK ((status = ANY (ARRAY['married'::text, 'divorced'::text, 'deceased'::text]))),
  constraint marriages_wife_family_check CHECK (((wife_family IS NULL) OR (char_length(wife_family) <= 60))),
  constraint marriages_wife_name_check CHECK (((wife_name IS NULL) OR ((char_length(btrim(wife_name)) >= 1) AND (char_length(btrim(wife_name)) <= 80)))),
  constraint marriages_wife_order_check CHECK (((wife_order >= 1) AND (wife_order <= 20)))
);

create table public.events (
  id bigint generated always as identity not null,
  title text not null,
  kind text default 'gathering'::text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone,
  location_name text,
  map_url text,
  description text,
  host_person_id bigint,
  created_by_name text,
  created_by_email text default private.my_email(),
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  constraint events_pkey PRIMARY KEY (id),
  constraint events_check CHECK (((ends_at IS NULL) OR (ends_at >= starts_at))),
  constraint events_description_check CHECK (((description IS NULL) OR (char_length(description) <= 3000))),
  constraint events_kind_check CHECK ((kind = ANY (ARRAY['wedding'::text, 'gathering'::text, 'meeting'::text, 'other'::text]))),
  constraint events_location_name_check CHECK (((location_name IS NULL) OR (char_length(location_name) <= 160))),
  constraint events_map_url_check CHECK (((map_url IS NULL) OR ((char_length(map_url) <= 600) AND (map_url ~* '^https?://'::text)))),
  constraint events_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 120)))
);

create table public.albums (
  id bigint generated always as identity not null,
  title text not null,
  event_id bigint,
  year integer,
  description text,
  cover_photo_id bigint,
  created_by_name text,
  created_by_email text default private.my_email(),
  created_at timestamp with time zone default now() not null,
  constraint albums_event_id_key UNIQUE (event_id),
  constraint albums_pkey PRIMARY KEY (id),
  constraint albums_description_check CHECK (((description IS NULL) OR (char_length(description) <= 1000))),
  constraint albums_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 120))),
  constraint albums_year_check CHECK (((year IS NULL) OR ((year >= 1900) AND (year <= 2100))))
);

create table public.photos (
  id bigint generated always as identity not null,
  album_id bigint not null,
  path text not null,
  thumb_path text not null,
  width integer,
  height integer,
  caption text,
  created_by_name text,
  created_by_email text default private.my_email(),
  created_at timestamp with time zone default now() not null,
  constraint photos_path_key UNIQUE (path),
  constraint photos_pkey PRIMARY KEY (id),
  constraint photos_caption_check CHECK (((caption IS NULL) OR (char_length(caption) <= 300)))
);

create table public.audit_log (
  id bigint generated always as identity not null,
  actor_name text not null,
  action text not null,
  target text,
  person_id bigint,
  kind text default 'edit'::text not null,
  created_at timestamp with time zone default now() not null,
  constraint audit_log_pkey PRIMARY KEY (id)
);

create table public.invitations (
  id bigint generated always as identity not null,
  slug text default substr(replace((gen_random_uuid())::text, '-'::text, ''::text), 1, 10) not null,
  event_id bigint,
  title text not null,
  welcome text,
  agenda jsonb default '[]'::jsonb not null,
  notes text,
  min_age integer default 15 not null,
  max_age integer default 40 not null,
  include_unknown_age boolean default true not null,
  gender text default 'm'::text not null,
  include_ids bigint[] default '{}'::bigint[] not null,
  exclude_ids bigint[] default '{}'::bigint[] not null,
  ask_phone boolean default true not null,
  ask_birth boolean default true not null,
  ask_photo boolean default true not null,
  deadline timestamp with time zone,
  is_open boolean default true not null,
  created_by_name text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  constraint invitations_slug_key UNIQUE (slug),
  constraint invitations_pkey PRIMARY KEY (id),
  constraint invitations_agenda_check CHECK ((jsonb_typeof(agenda) = 'array'::text)),
  constraint invitations_gender_check CHECK ((gender = ANY (ARRAY['m'::text, 'all'::text]))),
  constraint invitations_max_age_check CHECK (((max_age >= 1) AND (max_age <= 120))),
  constraint invitations_min_age_check CHECK (((min_age >= 0) AND (min_age <= 120))),
  constraint invitations_notes_check CHECK (((notes IS NULL) OR (char_length(notes) <= 1500))),
  constraint invitations_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 120))),
  constraint invitations_welcome_check CHECK (((welcome IS NULL) OR (char_length(welcome) <= 3000)))
);

create table public.invitation_responses (
  id bigint generated always as identity not null,
  invitation_id bigint not null,
  person_id bigint not null,
  status text not null,
  phone text,
  birth_year integer,
  photo_path text,
  note text,
  data_state text default 'none'::text not null,
  reviewed_by_name text,
  reviewed_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  constraint invitation_responses_invitation_id_person_id_key UNIQUE (invitation_id, person_id),
  constraint invitation_responses_pkey PRIMARY KEY (id),
  constraint invitation_responses_birth_year_check CHECK (((birth_year IS NULL) OR ((birth_year >= 1900) AND (birth_year <= 2100)))),
  constraint invitation_responses_data_state_check CHECK ((data_state = ANY (ARRAY['none'::text, 'pending'::text, 'applied'::text, 'dismissed'::text]))),
  constraint invitation_responses_note_check CHECK (((note IS NULL) OR (char_length(note) <= 300))),
  constraint invitation_responses_phone_check CHECK (((phone IS NULL) OR (phone ~ '^05[0-9]{8}$'::text))),
  constraint invitation_responses_photo_path_check CHECK (((photo_path IS NULL) OR (photo_path ~ '^people/[A-Za-z0-9_.-]+\.jpg$'::text))),
  constraint invitation_responses_status_check CHECK ((status = ANY (ARRAY['yes'::text, 'no'::text, 'maybe'::text])))
);

create table public.requests (
  id bigint generated always as identity not null,
  kind text not null,
  father_id bigint,
  target_id bigint,
  payload jsonb default '{}'::jsonb not null,
  submitter_name text not null,
  source text not null,
  submitted_by_email text,
  status text default 'pending'::text not null,
  reviewed_by_name text,
  reviewed_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  constraint requests_pkey PRIMARY KEY (id),
  constraint requests_check CHECK ((((kind = 'add'::text) AND (father_id IS NOT NULL)) OR ((kind <> 'add'::text) AND (target_id IS NOT NULL)))),
  constraint requests_kind_check CHECK ((kind = ANY (ARRAY['add'::text, 'edit'::text, 'death'::text]))),
  constraint requests_source_check CHECK ((source = ANY (ARRAY['public'::text, 'supervisor'::text]))),
  constraint requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))),
  constraint requests_submitter_name_check CHECK (((char_length(submitter_name) >= 1) AND (char_length(submitter_name) <= 80)))
);

create table public.site_settings (
  id integer default 1 not null,
  family_name text default 'العائلة'::text not null,
  nasab text default ''::text not null,
  online boolean default true not null,
  maintenance_msg text default 'نعمل حاليًا على تحديث شجرة العائلة.
نعود قريبًا بإذن الله.'::text not null,
  back_text text default ''::text not null,
  allow_supervisors boolean default true not null,
  show_women boolean default false not null,
  show_births boolean default true not null,
  supervisors_direct_default boolean default false not null,
  changed_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  show_wives boolean default false not null,
  constraint site_settings_pkey PRIMARY KEY (id),
  constraint site_settings_id_check CHECK ((id = 1)),
  constraint site_settings_nasab_check CHECK ((char_length(nasab) <= 200))
);

create table public.staff (
  id bigint generated always as identity not null,
  email text not null,
  display_name text not null,
  person_id bigint,
  role text not null,
  scope_root bigint,
  can_add boolean default true not null,
  can_edit boolean default true not null,
  can_delete boolean default false not null,
  can_publish boolean default false not null,
  active boolean default true not null,
  last_seen timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  constraint staff_email_key UNIQUE (email),
  constraint staff_pkey PRIMARY KEY (id),
  constraint staff_check CHECK (((role = 'admin'::text) OR (scope_root IS NOT NULL))),
  constraint staff_display_name_check CHECK (((char_length(display_name) >= 1) AND (char_length(display_name) <= 80))),
  constraint staff_email_check CHECK (((email = lower(btrim(email))) AND (POSITION(('@'::text) IN (email)) > 1))),
  constraint staff_role_check CHECK ((role = ANY (ARRAY['admin'::text, 'supervisor'::text])))
);

create table public.staff_scopes (
  staff_id bigint not null,
  root_id bigint not null,
  created_at timestamp with time zone default now() not null,
  constraint staff_scopes_pkey PRIMARY KEY (staff_id, root_id)
);

create table public.tournaments (
  id bigint generated always as identity not null,
  title text not null,
  game text default 'بلوت'::text not null,
  team_size smallint default 2 not null,
  starts_at timestamp with time zone,
  place text,
  reg_deadline timestamp with time zone,
  match_rule text,
  rules text,
  status text default 'draft'::text not null,
  created_by_name text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  archived boolean default false not null,
  constraint tournaments_pkey PRIMARY KEY (id),
  constraint tournaments_game_check CHECK (((char_length(game) >= 1) AND (char_length(game) <= 40))),
  constraint tournaments_match_rule_check CHECK ((char_length(match_rule) <= 60)),
  constraint tournaments_place_check CHECK ((char_length(place) <= 120)),
  constraint tournaments_rules_check CHECK ((char_length(rules) <= 3000)),
  constraint tournaments_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'open'::text, 'closed'::text, 'done'::text]))),
  constraint tournaments_team_size_check CHECK ((team_size = ANY (ARRAY[1, 2]))),
  constraint tournaments_title_check CHECK (((char_length(title) >= 2) AND (char_length(title) <= 80)))
);

create table public.tournament_entries (
  id bigint generated always as identity not null,
  tournament_id bigint not null,
  kind text not null,
  p1_id bigint not null,
  p2_id bigint,
  team_name text,
  phone text not null,
  phone2 text,
  status text default 'pending'::text not null,
  note text,
  created_at timestamp with time zone default now() not null,
  decided_at timestamp with time zone,
  decided_by text,
  constraint tournament_entries_pkey PRIMARY KEY (id),
  constraint tournament_entries_kind_check CHECK ((kind = ANY (ARRAY['team'::text, 'solo'::text]))),
  constraint tournament_entries_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))),
  constraint tournament_entries_team_name_check CHECK ((char_length(team_name) <= 30))
);

-- ===== foreign keys
alter table public.albums add constraint albums_cover_fk FOREIGN KEY (cover_photo_id) REFERENCES public.photos(id) ON DELETE SET NULL;
alter table public.albums add constraint albums_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.events(id) ON DELETE SET NULL;
alter table public.events add constraint events_host_person_id_fkey FOREIGN KEY (host_person_id) REFERENCES public.persons(id) ON DELETE SET NULL;
alter table public.invitation_responses add constraint invitation_responses_invitation_id_fkey FOREIGN KEY (invitation_id) REFERENCES public.invitations(id) ON DELETE CASCADE;
alter table public.invitation_responses add constraint invitation_responses_person_id_fkey FOREIGN KEY (person_id) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.invitations add constraint invitations_event_id_fkey FOREIGN KEY (event_id) REFERENCES public.events(id) ON DELETE SET NULL;
alter table public.marriages add constraint marriages_husband_id_fkey FOREIGN KEY (husband_id) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.marriages add constraint marriages_wife_person_id_fkey FOREIGN KEY (wife_person_id) REFERENCES public.persons(id) ON DELETE SET NULL;
alter table public.persons add constraint persons_father_id_fkey FOREIGN KEY (father_id) REFERENCES public.persons(id) ON DELETE RESTRICT;
alter table public.persons add constraint persons_mother_marriage_id_fkey FOREIGN KEY (mother_marriage_id) REFERENCES public.marriages(id) ON DELETE SET NULL;
alter table public.photos add constraint photos_album_id_fkey FOREIGN KEY (album_id) REFERENCES public.albums(id) ON DELETE CASCADE;
alter table public.requests add constraint requests_father_id_fkey FOREIGN KEY (father_id) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.requests add constraint requests_target_id_fkey FOREIGN KEY (target_id) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.staff add constraint staff_person_id_fkey FOREIGN KEY (person_id) REFERENCES public.persons(id) ON DELETE SET NULL;
alter table public.staff add constraint staff_scope_root_fkey FOREIGN KEY (scope_root) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.staff_scopes add constraint staff_scopes_root_id_fkey FOREIGN KEY (root_id) REFERENCES public.persons(id) ON DELETE CASCADE;
alter table public.staff_scopes add constraint staff_scopes_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff(id) ON DELETE CASCADE;
alter table public.tournament_entries add constraint tournament_entries_p1_id_fkey FOREIGN KEY (p1_id) REFERENCES public.persons(id);
alter table public.tournament_entries add constraint tournament_entries_p2_id_fkey FOREIGN KEY (p2_id) REFERENCES public.persons(id);
alter table public.tournament_entries add constraint tournament_entries_tournament_id_fkey FOREIGN KEY (tournament_id) REFERENCES public.tournaments(id);

-- ===== indexes
CREATE INDEX albums_event_idx ON public.albums USING btree (event_id);
CREATE INDEX albums_cover_idx ON public.albums USING btree (cover_photo_id);
CREATE INDEX audit_created_idx ON public.audit_log USING btree (created_at DESC);
CREATE INDEX events_starts_idx ON public.events USING btree (starts_at);
CREATE INDEX events_host_idx ON public.events USING btree (host_person_id);
CREATE INDEX inv_resp_person_idx ON public.invitation_responses USING btree (person_id);
CREATE INDEX invitations_event_idx ON public.invitations USING btree (event_id);
CREATE INDEX marriages_wife_person_idx ON public.marriages USING btree (wife_person_id);
CREATE INDEX marriages_husband_idx ON public.marriages USING btree (husband_id);
CREATE INDEX persons_father_idx ON public.persons USING btree (father_id);
CREATE UNIQUE INDEX persons_single_root ON public.persons USING btree ((true)) WHERE (father_id IS NULL);
CREATE INDEX persons_mother_idx ON public.persons USING btree (mother_marriage_id);
CREATE INDEX photos_album_idx ON public.photos USING btree (album_id, created_at);
CREATE INDEX requests_target_idx ON public.requests USING btree (target_id);
CREATE INDEX requests_status_idx ON public.requests USING btree (status);
CREATE INDEX requests_father_idx ON public.requests USING btree (father_id);
CREATE INDEX staff_scope_idx ON public.staff USING btree (scope_root);
CREATE INDEX staff_person_idx ON public.staff USING btree (person_id);
CREATE INDEX staff_scopes_root_idx ON public.staff_scopes USING btree (root_id);
CREATE INDEX tournament_entries_tid ON public.tournament_entries USING btree (tournament_id);

-- ===== private helpers
CREATE OR REPLACE FUNCTION private.actor_name()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select s.display_name from public.staff s where s.email = private.my_email() and s.active limit 1), 'النظام')
$function$;

CREATE OR REPLACE FUNCTION private.can(perm text, pid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select private.is_admin() or (pid is not null and exists (
    with recursive up as (
      select p.id, p.father_id from public.persons p where p.id = pid
      union all
      select p.id, p.father_id from public.persons p join up on p.id = up.father_id
    )
    select 1 from up
    join public.staff_scopes sc on sc.root_id = up.id
    join public.staff s on s.id = sc.staff_id
    where s.email = private.my_email() and s.active and s.role = 'supervisor'
      and case perm
            when 'view' then true
            when 'add' then s.can_add
            when 'publish' then s.can_add and s.can_publish
            when 'edit' then s.can_edit
            when 'delete' then s.can_delete
            else false end
  ))
$function$;

CREATE OR REPLACE FUNCTION private.check_mother()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.mother_marriage_id is not null and
     (select m.husband_id from public.marriages m where m.id = new.mother_marriage_id) is distinct from new.father_id then
    raise exception 'الأم المختارة ليست زوجة لأب هذا الشخص';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.invite_eligible(inv public.invitations, p public.persons)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case
    when p.id = any(inv.exclude_ids) then false
    when p.id = any(inv.include_ids) then true
    when p.visibility <> 'public' or coalesce(p.is_dead,false) or p.death_year is not null then false
    when inv.gender = 'm' and p.gender <> 'm' then false
    when p.birth_year is not null then (extract(year from now())::int - p.birth_year) between inv.min_age and inv.max_age
    when not inv.include_unknown_age then false
    -- unknown age: skip people who are clearly older (have grandchildren, or an adult child)
    when exists (select 1 from public.persons c join public.persons g on g.father_id = c.id where c.father_id = p.id) then false
    when exists (select 1 from public.persons c where c.father_id = p.id and c.birth_year is not null
                 and c.birth_year <= extract(year from now())::int - greatest(inv.max_age - 22, 10)) then false
    -- and people whose father is too young to have a son that old
    when exists (select 1 from public.persons f where f.id = p.father_id and f.birth_year is not null
                 and f.birth_year >= extract(year from now())::int - inv.min_age - 16) then false
    else true end
$function$;

CREATE OR REPLACE FUNCTION private.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists(select 1 from public.staff s where s.email = private.my_email() and s.role = 'admin' and s.active)
$function$;

CREATE OR REPLACE FUNCTION private.is_staff()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists(select 1 from public.staff s where s.email = private.my_email() and s.active)
$function$;

CREATE OR REPLACE FUNCTION private.lineage(pid bigint, n integer)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with recursive up as (
    select p.id, p.father_id, p.first_name, p.gender, 1 as lvl from public.persons p where p.id = pid
    union all
    select f.id, f.father_id, f.first_name, f.gender, up.lvl + 1 from public.persons f join up on f.id = up.father_id where up.lvl < n
  )
  select string_agg(first_name, ' بن ' order by lvl) from up
$function$;

CREATE OR REPLACE FUNCTION private.marriage_label(m public.marriages)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(m.wife_name, (select p.first_name from public.persons p where p.id = m.wife_person_id), 'زوجة')
$function$;

CREATE OR REPLACE FUNCTION private.marriages_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'أضاف زوجة لـ', private.person_label(new.husband_id), new.husband_id, 'add');
    return new;
  elsif tg_op = 'UPDATE' then
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'عدّل بيانات زوجة', private.person_label(new.husband_id), new.husband_id, 'edit');
    return new;
  else
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'حذف زوجة من', private.person_label(old.husband_id), old.husband_id, 'no');
    return old;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION private.media_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_table_name = 'events' then
    insert into public.audit_log(actor_name, action, target, kind)
    values (private.actor_name(), case tg_op when 'INSERT' then 'أضاف فعالية' when 'UPDATE' then 'عدّل فعالية' else 'حذف فعالية' end, coalesce(new.title, old.title), case tg_op when 'DELETE' then 'no' when 'UPDATE' then 'edit' else 'add' end);
  elsif tg_table_name = 'albums' then
    insert into public.audit_log(actor_name, action, target, kind)
    values (private.actor_name(), case tg_op when 'INSERT' then 'أنشأ ألبوم' else 'حذف ألبوم' end, coalesce(new.title, old.title), case tg_op when 'DELETE' then 'no' else 'add' end);
  end if;
  return coalesce(new, old);
end $function$;

CREATE OR REPLACE FUNCTION private.person_label(pid bigint)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.first_name || coalesce(' ' || case when p.gender = 'f' then 'بنت' else 'بن' end || ' ' || f.first_name, '')
  from public.persons p left join public.persons f on f.id = p.father_id where p.id = pid
$function$;

CREATE OR REPLACE FUNCTION private.persons_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare fname text;
begin
  if coalesce(current_setting('app.skip_audit', true), '') = '1' then return coalesce(new, old); end if;
  if tg_op = 'INSERT' then
    select first_name into fname from public.persons where id = new.father_id;
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'أضاف', new.first_name || coalesce(case when new.gender='f' then ' بنت ' else ' بن ' end || fname, ''), new.id, 'add');
    return new;
  elsif tg_op = 'UPDATE' then
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(),
            case when old.death_year is null and new.death_year is not null then 'سجّل وفاة' else 'عدّل بيانات' end,
            private.person_label(new.id), new.id, 'edit');
    return new;
  else
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'حذف', old.first_name, old.father_id, 'no');
    return old;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION private.persons_dead_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.death_year is not null then new.is_dead := true; end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.persons_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'UPDATE' then
    if new.father_id is distinct from old.father_id and not private.is_admin() then
      raise exception 'تغيير الأب متاح للمدير العام فقط';
    end if;
    new.updated_at := now();
  end if;
  if new.father_id is not null and new.father_id = new.id then
    raise exception 'لا يمكن أن يكون الشخص أبًا لنفسه';
  end if;
  if new.death_year is not null and new.birth_year is not null and new.death_year < new.birth_year then
    raise exception 'سنة الوفاة قبل سنة الميلاد';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.scope_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare nm text;
begin
  select display_name into nm from public.staff where id = coalesce(new.staff_id, old.staff_id);
  if nm is null then return coalesce(new, old); end if;
  if tg_op = 'INSERT' then
    if exists(select 1 from public.staff where id = new.staff_id and scope_root = new.root_id and created_at > now() - interval '5 seconds') then return new; end if;
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'أضاف فرعًا لإشراف', nm || ' — فرع ' || coalesce(private.person_label(new.root_id), ''), new.root_id, 'perm');
  else
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'أزال فرعًا من إشراف', nm || ' — فرع ' || coalesce(private.person_label(old.root_id), ''), old.root_id, 'perm');
  end if;
  return coalesce(new, old);
end $function$;

CREATE OR REPLACE FUNCTION private.settings_touch()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  new.updated_at := now();
  if new.online is distinct from old.online then
    new.changed_at := now();
    insert into public.audit_log(actor_name, action, target, kind)
    values (private.actor_name(), case when new.online then 'أعاد نشر الموقع' else 'أوقف الموقع مؤقتًا' end, 'للزوار', case when new.online then 'ok' else 'no' end);
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.site_visible()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select s.online from public.site_settings s where s.id = 1), true) or private.is_staff()
$function$;

CREATE OR REPLACE FUNCTION private.staff_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), case when new.role='admin' then 'أضاف مديرًا' else 'عيّن مشرفًا على فرع' end,
            coalesce(private.person_label(new.scope_root) || ' (' || new.display_name || ')', new.display_name), new.scope_root, 'sup');
    return new;
  elsif tg_op = 'UPDATE' then
    if (old.can_add, old.can_edit, old.can_delete, old.can_publish, old.active) is distinct from (new.can_add, new.can_edit, new.can_delete, new.can_publish, new.active) then
      insert into public.audit_log(actor_name, action, target, person_id, kind)
      values (private.actor_name(), 'عدّل صلاحيات', new.display_name, new.scope_root, 'perm');
    end if;
    return new;
  else
    insert into public.audit_log(actor_name, action, target, person_id, kind)
    values (private.actor_name(), 'ألغى إشراف', old.display_name, old.scope_root, 'no');
    return old;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION private.staff_scope_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare st public.staff; nxt bigint;
begin
  select * into st from public.staff where id = old.staff_id;
  if not found then return old; end if;           -- supervisor itself is being deleted
  select root_id into nxt from public.staff_scopes where staff_id = old.staff_id and root_id <> old.root_id order by created_at limit 1;
  if nxt is null then
    if exists(select 1 from public.persons where id = old.root_id) then
      raise exception 'لا بد أن يبقى للمشرف فرع واحد على الأقل';
    end if;
    return old;                                     -- branch person was deleted; cascade handles staff
  end if;
  if st.scope_root = old.root_id then
    update public.staff set scope_root = nxt where id = st.id;
  end if;
  return old;
end $function$;

CREATE OR REPLACE FUNCTION private.staff_scope_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.role = 'supervisor' and new.scope_root is not null then
    insert into public.staff_scopes(staff_id, root_id) values (new.id, new.scope_root) on conflict do nothing;
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.stamp_creator()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    new.created_by_email := private.my_email();
    new.created_by_name := private.actor_name();
  else
    new.created_by_email := old.created_by_email;
    new.created_by_name := old.created_by_name;
  end if;
  if tg_table_name = 'events' then new.updated_at := now(); end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.tour_eligible(p bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists(select 1 from public.persons x where x.id = p and x.gender = 'm' and x.visibility = 'public'
                and not coalesce(x.is_dead,false) and x.death_year is null)
$function$;

-- ===== public API (called from the site)
CREATE OR REPLACE FUNCTION public.apply_invite_response(p_id bigint, p_fields text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.invitation_responses; who text := private.actor_name(); n int := 0;
begin
  select * into r from public.invitation_responses where id = p_id for update;
  if not found then raise exception 'الرد غير موجود'; end if;
  if not private.can('edit', r.person_id) then raise exception 'ليست لديك صلاحية'; end if;
  if 'phone' = any(p_fields) and r.phone is not null then update public.persons set phone = r.phone where id = r.person_id; n := n + 1; end if;
  if 'birth' = any(p_fields) and r.birth_year is not null then update public.persons set birth_year = r.birth_year where id = r.person_id; n := n + 1; end if;
  if 'photo' = any(p_fields) and r.photo_path is not null then update public.persons set photo_path = r.photo_path where id = r.person_id; n := n + 1; end if;
  update public.invitation_responses set data_state = case when n > 0 then 'applied' else 'dismissed' end, reviewed_by_name = who, reviewed_at = now() where id = p_id;
  return jsonb_build_object('ok', true, 'applied', n);
end $function$;

CREATE OR REPLACE FUNCTION public.approve_request(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.requests; newid bigint; who text := private.actor_name(); ph text; mom bigint;
begin
  select * into r from public.requests where id = p_id and status = 'pending' for update;
  if not found then raise exception 'الطلب غير موجود أو تمت مراجعته'; end if;
  if not (private.is_admin() or (r.source = 'public' and private.can('publish', coalesce(r.father_id, r.target_id)))) then
    raise exception 'ليست لديك صلاحية اعتماد هذا الطلب';
  end if;
  perform set_config('app.skip_audit', '1', true);
  if r.kind = 'add' then
    ph := r.payload->>'photo_path';
    if ph is not null and ph !~ '^people/[A-Za-z0-9_.-]+\.jpg$' then ph := null; end if;
    mom := (r.payload->>'mother_marriage_id')::bigint;
    if mom is not null and not exists(select 1 from public.marriages m where m.id = mom and m.husband_id = r.father_id) then mom := null; end if;
    insert into public.persons(first_name, father_id, gender, birth_year, death_year, created_by_name, photo_path, mother_marriage_id, bio, occupation)
    values (r.payload->>'name', r.father_id, coalesce(r.payload->>'gender','m'),
            (r.payload->>'birth_year')::int, (r.payload->>'death_year')::int, r.submitter_name, ph, mom,
            left(nullif(btrim(coalesce(r.payload->>'bio','')),''), 4000),
            left(nullif(btrim(coalesce(r.payload->>'occupation','')),''), 60))
    returning id into newid;
  elsif r.kind = 'edit' then
    update public.persons set
      first_name = coalesce(nullif(r.payload->>'name',''), first_name),
      birth_year = coalesce((r.payload->>'birth_year')::int, birth_year)
    where id = r.target_id;
    newid := r.target_id;
  else
    update public.persons set death_year = coalesce((r.payload->>'death_year')::int, extract(year from now())::int) where id = r.target_id;
    newid := r.target_id;
  end if;
  perform set_config('app.skip_audit', '0', true);
  update public.requests set status = 'approved', reviewed_by_name = who, reviewed_at = now() where id = p_id;
  insert into public.audit_log(actor_name, action, target, person_id, kind)
  values (who, case r.kind when 'add' then 'اعتمد إضافة' when 'edit' then 'اعتمد تعديل' else 'اعتمد تسجيل وفاة' end,
          private.person_label(newid) || ' — طلب من ' || r.submitter_name, newid, 'ok');
  return jsonb_build_object('ok', true, 'person_id', newid);
end $function$;

-- ⚠️ غيّر CHANGE_ME@example.com إلى إيميل مدير العائلة. أول دخول بهذا الإيميل يصير هو المدير العام.
CREATE OR REPLACE FUNCTION public.claim_admin(p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null or private.my_email() = '' then raise exception 'سجّل الدخول أولًا'; end if;
  if private.my_email() <> lower(btrim('CHANGE_ME@example.com')) then raise exception 'هذا الحساب غير مخوّل بإدارة الموقع'; end if;
  perform pg_advisory_xact_lock(424242);
  if exists(select 1 from public.staff where role = 'admin') then raise exception 'يوجد مدير عام بالفعل'; end if;
  insert into public.staff(email, display_name, role) values (private.my_email(), left(coalesce(nullif(btrim(p_name),''),'المدير العام'), 80), 'admin');
  return jsonb_build_object('ok', true);
end $function$;

CREATE OR REPLACE FUNCTION public.get_family_tree()
 RETURNS TABLE(id bigint, first_name text, father_id bigint, gender character, birth_year integer, death_year integer, is_dead boolean, photo_path text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare s public.site_settings; staff_ok boolean;
begin
  select * into s from public.site_settings x where x.id = 1;
  staff_ok := private.is_admin() or (private.is_staff() and (s.online or s.allow_supervisors));
  if not s.online and not staff_ok then return; end if;
  return query
  with recursive t as (
    select p.id, p.first_name, p.father_id, p.gender, p.birth_year, p.death_year, p.is_dead, p.photo_path
    from public.persons p
    where p.father_id is null and (staff_ok or (p.visibility = 'public' and (p.gender = 'm' or s.show_women)))
    union all
    select p.id, p.first_name, p.father_id, p.gender, p.birth_year, p.death_year, p.is_dead, p.photo_path
    from public.persons p join t on p.father_id = t.id
    where staff_ok or (p.visibility = 'public' and (p.gender = 'm' or s.show_women))
  )
  select t.id, t.first_name, t.father_id, t.gender,
         case when staff_ok or s.show_births then t.birth_year end,
         case when staff_ok or s.show_births then t.death_year end,
         t.is_dead, t.photo_path
  from t;
end $function$;

CREATE OR REPLACE FUNCTION public.get_invitation(p_slug text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inv public.invitations; s public.site_settings; ev public.events;
begin
  select * into s from public.site_settings x where x.id = 1;
  select * into inv from public.invitations i where i.slug = p_slug;
  if not found then return jsonb_build_object('found', false); end if;
  if not s.online and not private.is_staff() then return jsonb_build_object('found', true, 'offline', true); end if;
  select * into ev from public.events e where e.id = inv.event_id;
  return jsonb_build_object(
    'found', true, 'slug', inv.slug, 'title', inv.title, 'welcome', inv.welcome, 'agenda', inv.agenda, 'notes', inv.notes,
    'deadline', inv.deadline, 'open', inv.is_open and (inv.deadline is null or inv.deadline > now()),
    'ask', jsonb_build_object('phone', inv.ask_phone, 'birth', inv.ask_birth, 'photo', inv.ask_photo),
    'family_name', s.family_name,
    'event', case when ev.id is null then null else jsonb_build_object('title', ev.title, 'kind', ev.kind, 'starts_at', ev.starts_at, 'ends_at', ev.ends_at,
              'location_name', ev.location_name, 'map_url', ev.map_url, 'id', ev.id) end,
    'counts', (select jsonb_build_object('yes', count(*) filter (where r.status='yes'), 'no', count(*) filter (where r.status='no'), 'maybe', count(*) filter (where r.status='maybe'))
               from public.invitation_responses r where r.invitation_id = inv.id),
    'people', coalesce((select jsonb_agg(jsonb_build_object(
                 'id', p.id, 'n', p.first_name, 'line', private.lineage(p.id, 4),
                 'need', jsonb_build_object('phone', inv.ask_phone and p.phone is null, 'birth', inv.ask_birth and p.birth_year is null, 'photo', inv.ask_photo and p.photo_path is null),
                 'status', (select r.status from public.invitation_responses r where r.invitation_id = inv.id and r.person_id = p.id))
               order by p.first_name)
               from public.persons p where private.invite_eligible(inv, p)), '[]'::jsonb)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.get_mothers()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.site_settings; ok boolean;
begin
  select * into s from public.site_settings x where x.id = 1;
  ok := private.is_staff() or s.show_wives;
  if not ok then return jsonb_build_object('visible', false); end if;
  return (
    with t as (select id from public.get_family_tree())
    select jsonb_build_object('visible', true,
      'marriages', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'husband_id', m.husband_id, 'name', private.marriage_label(m),
                     'family', m.wife_family, 'order', m.wife_order, 'status', m.status,
                     'wife_person_id', case when m.wife_person_id in (select id from t) then m.wife_person_id end) order by m.husband_id, m.wife_order, m.id)
                   from public.marriages m where m.husband_id in (select id from t)), '[]'::jsonb),
      'links', coalesce((select jsonb_object_agg(p.id::text, p.mother_marriage_id)
                   from public.persons p where p.mother_marriage_id is not null and p.id in (select id from t)), '{}'::jsonb))
  );
end $function$;

CREATE OR REPLACE FUNCTION public.get_occupations()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_object_agg(p.id::text, p.occupation), '{}'::jsonb)
  from public.persons p
  where p.occupation is not null and p.id in (select t.id from public.get_family_tree() t)
$function$;

CREATE OR REPLACE FUNCTION public.get_person_bio(p_id bigint)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.bio from public.persons p
  where p.id = p_id and p.id in (select t.id from public.get_family_tree() t)
$function$;

CREATE OR REPLACE FUNCTION public.get_site_status()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'family_name', s.family_name, 'nasab', s.nasab, 'online', s.online, 'msg', s.maintenance_msg, 'back', s.back_text,
    'show_births', s.show_births, 'is_staff', private.is_staff(), 'is_admin', private.is_admin(),
    'allow_supervisors', s.allow_supervisors)
  from public.site_settings s where s.id = 1
$function$;

CREATE OR REPLACE FUNCTION public.get_tournament(p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t public.tournaments; adm boolean := private.is_admin();
begin
  if not private.site_visible() then return null; end if;
  select * into t from public.tournaments x
   where not x.archived and (adm or x.status <> 'draft') and (p_id is null or x.id = p_id)
   order by (x.status = 'open') desc, x.id desc limit 1;
  if t.id is null then return null; end if;
  return jsonb_build_object(
    't', jsonb_build_object('id',t.id,'title',t.title,'game',t.game,'team_size',t.team_size,'starts_at',t.starts_at,'place',t.place,
                           'reg_deadline',t.reg_deadline,'match_rule',t.match_rule,'rules',t.rules,'status',t.status),
    'entries', coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'kind',e.kind,'p1',e.p1_id,'p2',e.p2_id,'team_name',e.team_name,'status',e.status) order by e.id)
                from public.tournament_entries e where e.tournament_id = t.id and e.status <> 'rejected'), '[]'::jsonb),
    'eligible', coalesce((select jsonb_agg(x.id) from public.persons x where private.tour_eligible(x.id)), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.get_tree()
 RETURNS TABLE(id bigint, first_name text, father_id bigint, gender character, birth_year integer, death_year integer, is_dead boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare s public.site_settings; staff_ok boolean;
begin
  select * into s from public.site_settings x where x.id = 1;
  staff_ok := private.is_admin() or (private.is_staff() and (s.online or s.allow_supervisors));
  if not s.online and not staff_ok then return; end if;
  return query
  with recursive t as (
    select p.id, p.first_name, p.father_id, p.gender, p.birth_year, p.death_year, p.is_dead
    from public.persons p
    where p.father_id is null and (staff_ok or (p.visibility = 'public' and (p.gender = 'm' or s.show_women)))
    union all
    select p.id, p.first_name, p.father_id, p.gender, p.birth_year, p.death_year, p.is_dead
    from public.persons p join t on p.father_id = t.id
    where staff_ok or (p.visibility = 'public' and (p.gender = 'm' or s.show_women))
  )
  select t.id, t.first_name, t.father_id, t.gender,
         case when staff_ok or s.show_births then t.birth_year end,
         case when staff_ok or s.show_births then t.death_year end,
         t.is_dead
  from t;
end $function$;

CREATE OR REPLACE FUNCTION public.invite_check(p_slug text, p_person bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inv public.invitations; p public.persons; s public.site_settings;
begin
  select * into s from public.site_settings x where x.id = 1;
  if not s.online then return jsonb_build_object('ok', false, 'error', 'الموقع متوقف حاليًا'); end if;
  select * into inv from public.invitations i where i.slug = p_slug;
  if not found then return jsonb_build_object('ok', false, 'error', 'الدعوة غير موجودة'); end if;
  if not inv.is_open or (inv.deadline is not null and inv.deadline <= now()) then return jsonb_build_object('ok', false, 'error', 'انتهى وقت تأكيد الحضور'); end if;
  select * into p from public.persons x where x.id = p_person;
  if not found or not private.invite_eligible(inv, p) then return jsonb_build_object('ok', false, 'error', 'هذا الاسم غير موجود في قائمة المدعوين'); end if;
  return jsonb_build_object('ok', true, 'inv_id', inv.id, 'title', inv.title, 'label', private.lineage(p.id, 3),
    'ask', jsonb_build_object('phone', inv.ask_phone and p.phone is null, 'birth', inv.ask_birth and p.birth_year is null, 'photo', inv.ask_photo and p.photo_path is null));
end $function$;

CREATE OR REPLACE FUNCTION public.list_tournaments()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when private.site_visible() then coalesce(jsonb_agg(jsonb_build_object(
    'id',t.id,'title',t.title,'game',t.game,'team_size',t.team_size,'status',t.status,'starts_at',t.starts_at,'place',t.place,'reg_deadline',t.reg_deadline,
    'count',(select count(*) from public.tournament_entries e where e.tournament_id = t.id and e.status <> 'rejected'))
    order by (t.status = 'open') desc, t.id desc), '[]'::jsonb) end
  from public.tournaments t where not t.archived and (private.is_admin() or t.status <> 'draft')
$function$;

CREATE OR REPLACE FUNCTION public.my_staff()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare st public.staff;
begin
  if auth.uid() is null then return jsonb_build_object('signed_in', false); end if;
  select * into st from public.staff where email = private.my_email() and active limit 1;
  if found then update public.staff set last_seen = now() where id = st.id; end if;
  return jsonb_build_object('signed_in', true, 'email', private.my_email(),
    'has_admin', exists(select 1 from public.staff where role = 'admin' and active),
    'staff', case when found then to_jsonb(st) || jsonb_build_object('scopes',
       coalesce((select jsonb_agg(sc.root_id order by sc.created_at) from public.staff_scopes sc where sc.staff_id = st.id), '[]'::jsonb)) end);
end $function$;

CREATE OR REPLACE FUNCTION public.reject_request(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.requests; who text := private.actor_name();
begin
  select * into r from public.requests where id = p_id and status = 'pending' for update;
  if not found then raise exception 'الطلب غير موجود أو تمت مراجعته'; end if;
  if not (private.is_admin() or (r.source = 'public' and private.can('publish', coalesce(r.father_id, r.target_id)))) then
    raise exception 'ليست لديك صلاحية';
  end if;
  update public.requests set status = 'rejected', reviewed_by_name = who, reviewed_at = now() where id = p_id;
  insert into public.audit_log(actor_name, action, target, person_id, kind)
  values (who, 'رفض طلبًا من', r.submitter_name, coalesce(r.father_id, r.target_id), 'no');
  return jsonb_build_object('ok', true);
end $function$;

CREATE OR REPLACE FUNCTION public.submit_suggestion(p_kind text, p_person bigint, p_submitter text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.site_settings; nm text; yr int;
begin
  select * into s from public.site_settings x where x.id = 1;
  if not s.online then raise exception 'الموقع متوقف حاليًا'; end if;
  if p_kind not in ('add','edit','death') then raise exception 'نوع غير معروف'; end if;
  if char_length(btrim(coalesce(p_submitter,''))) not between 2 and 80 then raise exception 'اكتب اسمك'; end if;
  if not exists (select 1 from public.persons where id = p_person and visibility = 'public') then raise exception 'الشخص غير موجود'; end if;
  if (select count(*) from public.requests where status = 'pending' and source = 'public' and created_at > now() - interval '1 hour') > 60 then
    raise exception 'عدد كبير من الطلبات، حاول لاحقًا';
  end if;
  nm := btrim(coalesce(p_payload->>'name',''));
  yr := nullif(p_payload->>'birth_year','')::int;
  if p_kind = 'add' and char_length(nm) not between 1 and 40 then raise exception 'اكتب الاسم'; end if;
  insert into public.requests(kind, father_id, target_id, payload, submitter_name, source)
  values (p_kind,
          case when p_kind = 'add' then p_person end,
          case when p_kind <> 'add' then p_person end,
          jsonb_strip_nulls(jsonb_build_object(
            'name', nullif(nm,''), 'gender', case when p_payload->>'gender' = 'f' then 'f' else 'm' end,
            'birth_year', yr, 'death_year', nullif(p_payload->>'death_year','')::int,
            'note', left(nullif(btrim(coalesce(p_payload->>'note','')),''), 500))),
          btrim(p_submitter), 'public');
  return jsonb_build_object('ok', true);
end $function$;

CREATE OR REPLACE FUNCTION public.tournament_pair(p_a bigint, p_b bigint, p_team text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.tournament_entries; b public.tournament_entries; who text;
begin
  if not private.is_admin() then raise exception 'غير مصرح'; end if;
  select * into a from public.tournament_entries where id = p_a for update;
  select * into b from public.tournament_entries where id = p_b for update;
  if a.id is null or b.id is null or a.id = b.id or a.tournament_id <> b.tournament_id
     or a.kind <> 'solo' or b.kind <> 'solo' or a.status = 'rejected' or b.status = 'rejected' then
    raise exception 'اختر لاعبَين منفردَين من نفس البطولة';
  end if;
  who := (select s.display_name from public.staff s where s.email = private.my_email());
  update public.tournament_entries set kind = 'team', p2_id = b.p1_id, phone2 = b.phone,
    team_name = nullif(left(btrim(coalesce(p_team,'')),30),''), status = 'approved', decided_at = now(), decided_by = who
  where id = a.id;
  update public.tournament_entries set status = 'rejected', note = 'دُمج في فريق #' || a.id, decided_at = now(), decided_by = who
  where id = b.id;
  return jsonb_build_object('ok', true);
end $function$;

CREATE OR REPLACE FUNCTION public.tournament_register(p_tid bigint, p_p1 bigint, p_p2 bigint, p_team text, p_phone text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t public.tournaments; ph text; tn text; new_id bigint; k text;
begin
  if not private.site_visible() then raise exception 'الموقع متوقف حاليًا'; end if;
  select * into t from public.tournaments x where x.id = p_tid and not x.archived for update;
  if t.id is null or (t.status = 'draft' and not private.is_admin()) then raise exception 'البطولة غير موجودة'; end if;
  if t.status <> 'open' and not (t.status = 'draft' and private.is_admin()) then raise exception 'التسجيل مغلق'; end if;
  if t.reg_deadline is not null and now() > t.reg_deadline then raise exception 'انتهى موعد التسجيل'; end if;
  if t.team_size = 1 then p_p2 := null; end if;
  if p_p1 is null or not private.tour_eligible(p_p1) then raise exception 'اختر اسم اللاعب من الشجرة'; end if;
  if p_p2 is not null and not private.tour_eligible(p_p2) then raise exception 'اختر اسم الشريك من الشجرة'; end if;
  if p_p1 = p_p2 then raise exception 'اختر شريكًا غير نفسك'; end if;
  if exists(select 1 from public.tournament_entries e where e.tournament_id = t.id and e.status <> 'rejected'
            and (e.p1_id in (p_p1, p_p2) or e.p2_id in (p_p1, p_p2))) then
    raise exception 'مسجّل مسبقًا في هذه البطولة';
  end if;
  ph := regexp_replace(translate(coalesce(p_phone,''), '٠١٢٣٤٥٦٧٨٩', '0123456789'), '\D', '', 'g');
  if ph ~ '^9665\d{8}$' then ph := '0' || substr(ph, 4); elsif ph ~ '^5\d{8}$' then ph := '0' || ph; end if;
  if ph !~ '^05\d{8}$' then raise exception 'اكتب رقم جوال صحيح يبدأ بـ 05'; end if;
  tn := nullif(btrim(coalesce(p_team,'')), '');
  if char_length(tn) > 30 then raise exception 'اسم الفريق طويل، اختصره إلى 30 حرفًا'; end if;
  if (select count(*) from public.tournament_entries e where e.created_at > now() - interval '1 hour') > 150 then
    raise exception 'عدد كبير من الطلبات، حاول بعد قليل';
  end if;
  k := case when t.team_size = 2 and p_p2 is null then 'solo' else 'team' end;
  insert into public.tournament_entries(tournament_id, kind, p1_id, p2_id, team_name, phone)
  values (t.id, k, p_p1, p_p2, case when k = 'team' and t.team_size = 2 then tn end, ph)
  returning id into new_id;
  return jsonb_build_object('ok', true, 'id', new_id);
end $function$;

-- ===== triggers
CREATE TRIGGER albums_audit AFTER INSERT OR DELETE ON public.albums FOR EACH ROW EXECUTE FUNCTION private.media_audit();
CREATE TRIGGER albums_stamp BEFORE INSERT OR UPDATE ON public.albums FOR EACH ROW EXECUTE FUNCTION private.stamp_creator();
CREATE TRIGGER events_audit AFTER INSERT OR DELETE OR UPDATE ON public.events FOR EACH ROW EXECUTE FUNCTION private.media_audit();
CREATE TRIGGER events_stamp BEFORE INSERT OR UPDATE ON public.events FOR EACH ROW EXECUTE FUNCTION private.stamp_creator();
CREATE TRIGGER marriages_audit AFTER INSERT OR DELETE OR UPDATE ON public.marriages FOR EACH ROW EXECUTE FUNCTION private.marriages_audit();
CREATE TRIGGER persons_audit AFTER INSERT OR DELETE OR UPDATE ON public.persons FOR EACH ROW EXECUTE FUNCTION private.persons_audit();
CREATE TRIGGER persons_check_mother BEFORE INSERT OR UPDATE OF mother_marriage_id, father_id ON public.persons FOR EACH ROW EXECUTE FUNCTION private.check_mother();
CREATE TRIGGER persons_dead_sync BEFORE INSERT OR UPDATE ON public.persons FOR EACH ROW EXECUTE FUNCTION private.persons_dead_sync();
CREATE TRIGGER persons_guard BEFORE INSERT OR UPDATE ON public.persons FOR EACH ROW EXECUTE FUNCTION private.persons_guard();
CREATE TRIGGER photos_stamp BEFORE INSERT OR UPDATE ON public.photos FOR EACH ROW EXECUTE FUNCTION private.stamp_creator();
CREATE TRIGGER settings_touch BEFORE UPDATE ON public.site_settings FOR EACH ROW EXECUTE FUNCTION private.settings_touch();
CREATE TRIGGER staff_audit AFTER INSERT OR DELETE OR UPDATE ON public.staff FOR EACH ROW EXECUTE FUNCTION private.staff_audit();
CREATE TRIGGER staff_scope_sync AFTER INSERT OR UPDATE OF scope_root ON public.staff FOR EACH ROW EXECUTE FUNCTION private.staff_scope_sync();
CREATE TRIGGER staff_scope_guard BEFORE DELETE ON public.staff_scopes FOR EACH ROW EXECUTE FUNCTION private.staff_scope_guard();
CREATE TRIGGER staff_scopes_audit AFTER INSERT OR DELETE ON public.staff_scopes FOR EACH ROW EXECUTE FUNCTION private.scope_audit();

-- ===== row level security
alter table public.albums enable row level security;
alter table public.audit_log enable row level security;
alter table public.events enable row level security;
alter table public.invitation_responses enable row level security;
alter table public.invitations enable row level security;
alter table public.marriages enable row level security;
alter table public.persons enable row level security;
alter table public.photos enable row level security;
alter table public.requests enable row level security;
alter table public.site_settings enable row level security;
alter table public.staff enable row level security;
alter table public.staff_scopes enable row level security;
alter table public.tournament_entries enable row level security;
alter table public.tournaments enable row level security;

create policy albums_delete on public.albums as PERMISSIVE for DELETE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))));
create policy albums_insert on public.albums as PERMISSIVE for INSERT to authenticated
  with check (private.is_staff());
create policy albums_read on public.albums as PERMISSIVE for SELECT to anon, authenticated
  using (private.site_visible());
create policy albums_update on public.albums as PERMISSIVE for UPDATE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))))
  with check (private.is_staff());
create policy audit_read on public.audit_log as PERMISSIVE for SELECT to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (person_id IS NOT NULL) AND private.can('view'::text, person_id))));
create policy events_delete on public.events as PERMISSIVE for DELETE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))));
create policy events_insert on public.events as PERMISSIVE for INSERT to authenticated
  with check (private.is_staff());
create policy events_read on public.events as PERMISSIVE for SELECT to anon, authenticated
  using (private.site_visible());
create policy events_update on public.events as PERMISSIVE for UPDATE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))))
  with check (private.is_staff());
create policy invr_delete on public.invitation_responses as PERMISSIVE for DELETE to authenticated
  using (private.is_admin());
create policy invr_read on public.invitation_responses as PERMISSIVE for SELECT to authenticated
  using ((private.is_admin() OR private.can('view'::text, person_id)));
create policy inv_delete on public.invitations as PERMISSIVE for DELETE to authenticated
  using (private.is_admin());
create policy inv_insert on public.invitations as PERMISSIVE for INSERT to authenticated
  with check (private.is_admin());
create policy inv_read on public.invitations as PERMISSIVE for SELECT to authenticated
  using (private.is_staff());
create policy inv_update on public.invitations as PERMISSIVE for UPDATE to authenticated
  using (private.is_admin())
  with check (private.is_admin());
create policy marriages_delete on public.marriages as PERMISSIVE for DELETE to authenticated
  using (private.can('edit'::text, husband_id));
create policy marriages_insert on public.marriages as PERMISSIVE for INSERT to authenticated
  with check (private.can('edit'::text, husband_id));
create policy marriages_read on public.marriages as PERMISSIVE for SELECT to authenticated
  using (private.can('view'::text, husband_id));
create policy marriages_update on public.marriages as PERMISSIVE for UPDATE to authenticated
  using (private.can('edit'::text, husband_id))
  with check (private.can('edit'::text, husband_id));
create policy persons_delete on public.persons as PERMISSIVE for DELETE to authenticated
  using (private.can('delete'::text, id));
create policy persons_insert on public.persons as PERMISSIVE for INSERT to authenticated
  with check ((((father_id IS NULL) AND private.is_admin()) OR ((father_id IS NOT NULL) AND private.can('publish'::text, father_id))));
create policy persons_read on public.persons as PERMISSIVE for SELECT to authenticated
  using (private.can('view'::text, id));
create policy persons_update on public.persons as PERMISSIVE for UPDATE to authenticated
  using (private.can('edit'::text, id))
  with check ((private.can('edit'::text, id) OR private.is_admin()));
create policy photos_delete on public.photos as PERMISSIVE for DELETE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))));
create policy photos_insert on public.photos as PERMISSIVE for INSERT to authenticated
  with check (private.is_staff());
create policy photos_read on public.photos as PERMISSIVE for SELECT to anon, authenticated
  using (private.site_visible());
create policy photos_update on public.photos as PERMISSIVE for UPDATE to authenticated
  using ((private.is_admin() OR (private.is_staff() AND (created_by_email = private.my_email()))))
  with check (private.is_staff());
create policy requests_insert on public.requests as PERMISSIVE for INSERT to authenticated
  with check (((source = 'supervisor'::text) AND (status = 'pending'::text) AND (kind = 'add'::text) AND (submitted_by_email = private.my_email()) AND private.can('add'::text, father_id)));
create policy requests_read on public.requests as PERMISSIVE for SELECT to authenticated
  using ((private.is_admin() OR private.can('view'::text, COALESCE(father_id, target_id))));
create policy settings_read on public.site_settings as PERMISSIVE for SELECT to authenticated
  using (private.is_staff());
create policy settings_write on public.site_settings as PERMISSIVE for UPDATE to authenticated
  using (private.is_admin())
  with check (private.is_admin());
create policy staff_delete on public.staff as PERMISSIVE for DELETE to authenticated
  using ((private.is_admin() AND (email <> private.my_email())));
create policy staff_insert on public.staff as PERMISSIVE for INSERT to authenticated
  with check (private.is_admin());
create policy staff_read on public.staff as PERMISSIVE for SELECT to authenticated
  using ((private.is_admin() OR (email = private.my_email())));
create policy staff_update on public.staff as PERMISSIVE for UPDATE to authenticated
  using (private.is_admin())
  with check (private.is_admin());
create policy scopes_delete on public.staff_scopes as PERMISSIVE for DELETE to authenticated
  using (private.is_admin());
create policy scopes_insert on public.staff_scopes as PERMISSIVE for INSERT to authenticated
  with check (private.is_admin());
create policy scopes_read on public.staff_scopes as PERMISSIVE for SELECT to authenticated
  using ((private.is_admin() OR (EXISTS ( SELECT 1
   FROM public.staff s
  WHERE ((s.id = staff_scopes.staff_id) AND (s.email = private.my_email()))))));
create policy tent_read on public.tournament_entries as PERMISSIVE for SELECT to authenticated
  using (private.is_admin());
create policy tent_update on public.tournament_entries as PERMISSIVE for UPDATE to authenticated
  using (private.is_admin())
  with check (private.is_admin());
create policy tour_insert on public.tournaments as PERMISSIVE for INSERT to authenticated
  with check (private.is_admin());
create policy tour_read on public.tournaments as PERMISSIVE for SELECT to anon, authenticated
  using ((private.is_admin() OR ((status <> 'draft'::text) AND (NOT archived) AND private.site_visible())));
create policy tour_update on public.tournaments as PERMISSIVE for UPDATE to authenticated
  using (private.is_admin())
  with check (private.is_admin());

-- ===== grants (same as the live site: visitors only reach what the policies and functions above allow)
revoke all on public.audit_log, public.invitation_responses, public.invitations, public.marriages, public.persons,
  public.requests, public.site_settings, public.staff, public.staff_scopes from anon;
revoke all on public.albums, public.events, public.photos from anon;
grant select on public.albums, public.events, public.photos to anon;

revoke execute on function public.apply_invite_response(bigint, text[]), public.approve_request(bigint), public.claim_admin(text),
  public.my_staff(), public.reject_request(bigint) from public, anon;
revoke execute on function public.get_family_tree(), public.get_tree() from public;
revoke execute on function public.invite_check(text, bigint) from public, anon, authenticated;

-- ===== photo storage
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 8388608, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy photos_bucket_delete on storage.objects as PERMISSIVE for DELETE to authenticated
  using (((bucket_id = 'photos'::text) AND (private.is_admin() OR (private.is_staff() AND (owner_id = (auth.uid())::text)))));
create policy photos_bucket_insert on storage.objects as PERMISSIVE for INSERT to authenticated
  with check (((bucket_id = 'photos'::text) AND private.is_staff()));

-- ===== first settings row (family name and nasab can be changed later from the admin panel)
insert into public.site_settings (id, family_name) values (1, 'العائلة') on conflict (id) do nothing;
