-- ============================================================================
-- EC Communication V2 - Supabase Database, RLS, Storage & Realtime Schema
-- Idempotent script: safe to re-run repeatedly in Supabase SQL Editor.
-- ============================================================================

-- 1. Extensions
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 2. Tables
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  profile_id text UNIQUE NOT NULL CHECK (profile_id ~ '^EC-[A-Z0-9]{8}$'),
  email text NOT NULL DEFAULT '',
  name text NOT NULL DEFAULT '',
  preferred_language text NOT NULL DEFAULT 'en',
  profile_image_url text,
  is_online boolean NOT NULL DEFAULT false,
  last_seen timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.friends (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  friend_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT friends_no_self CHECK (user_id <> friend_id),
  CONSTRAINT friends_unique_pair UNIQUE (user_id, friend_id)
);

CREATE TABLE IF NOT EXISTS public.friend_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  receiver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'rejected', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT friend_requests_no_self CHECK (sender_id <> receiver_id),
  CONSTRAINT friend_requests_unique_pair UNIQUE (sender_id, receiver_id)
);

CREATE TABLE IF NOT EXISTS public.messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  receiver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  content text NOT NULL DEFAULT '',
  type text NOT NULL DEFAULT 'text',
  status text NOT NULL DEFAULT 'sent'
    CHECK (status IN ('sending', 'sent', 'delivered', 'read')),
  media_url text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.call_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  caller_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  callee_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  call_type text NOT NULL DEFAULT 'video'
    CHECK (call_type IN ('audio', 'video')),
  status text NOT NULL DEFAULT 'ringing'
    CHECK (status IN ('ringing', 'ongoing', 'completed', 'missed', 'rejected', 'failed', 'cancelled')),
  started_at timestamptz NOT NULL DEFAULT now(),
  answered_at timestamptz,
  ended_at timestamptz,
  duration_seconds integer NOT NULL DEFAULT 0 CHECK (duration_seconds >= 0),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT call_history_no_self CHECK (caller_id <> callee_id)
);

CREATE TABLE IF NOT EXISTS public.fcm_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  token text NOT NULL,
  platform text NOT NULL DEFAULT 'android',
  device_id text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fcm_tokens_unique_user_token UNIQUE (user_id, token)
);

-- 3. Indexes
CREATE INDEX IF NOT EXISTS idx_messages_sender_receiver_created_at
  ON public.messages (sender_id, receiver_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_messages_receiver_sender_created_at
  ON public.messages (receiver_id, sender_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_profiles_profile_id
  ON public.profiles (profile_id);

CREATE INDEX IF NOT EXISTS idx_friends_user_id
  ON public.friends (user_id);

CREATE INDEX IF NOT EXISTS idx_friends_friend_id
  ON public.friends (friend_id);

CREATE INDEX IF NOT EXISTS idx_friend_requests_receiver_status
  ON public.friend_requests (receiver_id, status);

CREATE INDEX IF NOT EXISTS idx_call_history_caller_created_at
  ON public.call_history (caller_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_call_history_callee_created_at
  ON public.call_history (callee_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_fcm_tokens_user_id
  ON public.fcm_tokens (user_id);

-- 4. Updated-at Trigger Helper
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_set_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_friend_requests_set_updated_at ON public.friend_requests;
CREATE TRIGGER trg_friend_requests_set_updated_at
  BEFORE UPDATE ON public.friend_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_messages_set_updated_at ON public.messages;
CREATE TRIGGER trg_messages_set_updated_at
  BEFORE UPDATE ON public.messages
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_fcm_tokens_set_updated_at ON public.fcm_tokens;
CREATE TRIGGER trg_fcm_tokens_set_updated_at
  BEFORE UPDATE ON public.fcm_tokens
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 5. Unique EC-XXXXXXXX Profile ID Generator & Auth User Trigger
CREATE OR REPLACE FUNCTION public.generate_ec_profile_id()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  candidate text;
BEGIN
  LOOP
    candidate := 'EC-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    EXIT WHEN NOT EXISTS (
      SELECT 1 FROM public.profiles p WHERE p.profile_id = candidate
    );
  END LOOP;
  RETURN candidate;
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  resolved_name text;
  resolved_lang text;
  resolved_avatar text;
BEGIN
  resolved_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'name'), ''),
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    split_part(COALESCE(NEW.email, ''), '@', 1),
    'EC User'
  );
  resolved_lang := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'preferred_language'), ''),
    'en'
  );
  resolved_avatar := NULLIF(trim(NEW.raw_user_meta_data ->> 'avatar_url'), '');

  INSERT INTO public.profiles (
    id,
    profile_id,
    email,
    name,
    preferred_language,
    profile_image_url
  )
  VALUES (
    NEW.id,
    public.generate_ec_profile_id(),
    COALESCE(NEW.email, ''),
    resolved_name,
    resolved_lang,
    resolved_avatar
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- 6. Row Level Security (RLS)
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friends ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fcm_tokens ENABLE ROW LEVEL SECURITY;

-- profiles policies
DROP POLICY IF EXISTS profiles_select_authenticated ON public.profiles;
CREATE POLICY profiles_select_authenticated
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS profiles_insert_self ON public.profiles;
CREATE POLICY profiles_insert_self
  ON public.profiles
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS profiles_update_self ON public.profiles;
CREATE POLICY profiles_update_self
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS profiles_delete_self ON public.profiles;
CREATE POLICY profiles_delete_self
  ON public.profiles
  FOR DELETE
  TO authenticated
  USING (auth.uid() = id);

-- friends policies
DROP POLICY IF EXISTS friends_select_participant ON public.friends;
CREATE POLICY friends_select_participant
  ON public.friends
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id OR auth.uid() = friend_id);

DROP POLICY IF EXISTS friends_insert_participant ON public.friends;
CREATE POLICY friends_insert_participant
  ON public.friends
  FOR INSERT
  TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    OR (
      auth.uid() = friend_id
      AND EXISTS (
        SELECT 1
        FROM public.friend_requests fr
        WHERE fr.status = 'accepted'
          AND (
            (fr.sender_id = user_id AND fr.receiver_id = friend_id)
            OR (fr.sender_id = friend_id AND fr.receiver_id = user_id)
          )
      )
    )
  );

DROP POLICY IF EXISTS friends_delete_participant ON public.friends;
CREATE POLICY friends_delete_participant
  ON public.friends
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id OR auth.uid() = friend_id);

-- friend_requests policies
DROP POLICY IF EXISTS friend_requests_select_participant ON public.friend_requests;
CREATE POLICY friend_requests_select_participant
  ON public.friend_requests
  FOR SELECT
  TO authenticated
  USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

DROP POLICY IF EXISTS friend_requests_insert_sender ON public.friend_requests;
CREATE POLICY friend_requests_insert_sender
  ON public.friend_requests
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = sender_id AND sender_id <> receiver_id);

DROP POLICY IF EXISTS friend_requests_update_participant ON public.friend_requests;
CREATE POLICY friend_requests_update_participant
  ON public.friend_requests
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = sender_id OR auth.uid() = receiver_id)
  WITH CHECK (auth.uid() = sender_id OR auth.uid() = receiver_id);

DROP POLICY IF EXISTS friend_requests_delete_participant ON public.friend_requests;
CREATE POLICY friend_requests_delete_participant
  ON public.friend_requests
  FOR DELETE
  TO authenticated
  USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

-- messages policies (select/insert/update participants, delete sender only)
DROP POLICY IF EXISTS messages_select_participants ON public.messages;
CREATE POLICY messages_select_participants
  ON public.messages
  FOR SELECT
  TO authenticated
  USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

DROP POLICY IF EXISTS messages_insert_sender ON public.messages;
CREATE POLICY messages_insert_sender
  ON public.messages
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = sender_id);

DROP POLICY IF EXISTS messages_update_participants ON public.messages;
CREATE POLICY messages_update_participants
  ON public.messages
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = sender_id OR auth.uid() = receiver_id)
  WITH CHECK (auth.uid() = sender_id OR auth.uid() = receiver_id);

DROP POLICY IF EXISTS messages_delete_sender_only ON public.messages;
CREATE POLICY messages_delete_sender_only
  ON public.messages
  FOR DELETE
  TO authenticated
  USING (auth.uid() = sender_id);

-- call_history policies
DROP POLICY IF EXISTS call_history_select_participants ON public.call_history;
CREATE POLICY call_history_select_participants
  ON public.call_history
  FOR SELECT
  TO authenticated
  USING (auth.uid() = caller_id OR auth.uid() = callee_id);

DROP POLICY IF EXISTS call_history_insert_caller ON public.call_history;
CREATE POLICY call_history_insert_caller
  ON public.call_history
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = caller_id);

DROP POLICY IF EXISTS call_history_update_participants ON public.call_history;
CREATE POLICY call_history_update_participants
  ON public.call_history
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = caller_id OR auth.uid() = callee_id)
  WITH CHECK (auth.uid() = caller_id OR auth.uid() = callee_id);

DROP POLICY IF EXISTS call_history_delete_participants ON public.call_history;
CREATE POLICY call_history_delete_participants
  ON public.call_history
  FOR DELETE
  TO authenticated
  USING (auth.uid() = caller_id OR auth.uid() = callee_id);

-- fcm_tokens policies
DROP POLICY IF EXISTS fcm_tokens_select_owner ON public.fcm_tokens;
CREATE POLICY fcm_tokens_select_owner
  ON public.fcm_tokens
  FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS fcm_tokens_insert_owner ON public.fcm_tokens;
CREATE POLICY fcm_tokens_insert_owner
  ON public.fcm_tokens
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS fcm_tokens_update_owner ON public.fcm_tokens;
CREATE POLICY fcm_tokens_update_owner
  ON public.fcm_tokens
  FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS fcm_tokens_delete_owner ON public.fcm_tokens;
CREATE POLICY fcm_tokens_delete_owner
  ON public.fcm_tokens
  FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- 7. Storage Buckets & RLS Policies
INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO UPDATE
  SET name = EXCLUDED.name,
      public = EXCLUDED.public;

INSERT INTO storage.buckets (id, name, public)
VALUES ('chat_media', 'chat_media', false)
ON CONFLICT (id) DO UPDATE
  SET name = EXCLUDED.name,
      public = EXCLUDED.public;

-- avatars bucket policies (avatars/<auth.uid()>/... or avatars/profile_images/<auth.uid()>/...)
DROP POLICY IF EXISTS avatars_select_public ON storage.objects;
CREATE POLICY avatars_select_public
  ON storage.objects
  FOR SELECT
  TO public
  USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS avatars_insert_owner ON storage.objects;
CREATE POLICY avatars_insert_owner
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'avatars'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR (
        (storage.foldername(name))[1] = 'profile_images'
        AND (storage.foldername(name))[2] = auth.uid()::text
      )
    )
  );

DROP POLICY IF EXISTS avatars_update_owner ON storage.objects;
CREATE POLICY avatars_update_owner
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR (
        (storage.foldername(name))[1] = 'profile_images'
        AND (storage.foldername(name))[2] = auth.uid()::text
      )
    )
  )
  WITH CHECK (
    bucket_id = 'avatars'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR (
        (storage.foldername(name))[1] = 'profile_images'
        AND (storage.foldername(name))[2] = auth.uid()::text
      )
    )
  );

DROP POLICY IF EXISTS avatars_delete_owner ON storage.objects;
CREATE POLICY avatars_delete_owner
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR (
        (storage.foldername(name))[1] = 'profile_images'
        AND (storage.foldername(name))[2] = auth.uid()::text
      )
    )
  );

-- chat_media bucket policies (chat_media/<auth.uid()>/...)
DROP POLICY IF EXISTS chat_media_select_participants ON storage.objects;
CREATE POLICY chat_media_select_participants
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'chat_media'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR EXISTS (
        SELECT 1
        FROM public.messages m
        WHERE m.media_url IS NOT NULL
          AND position(storage.objects.name IN m.media_url) > 0
          AND (m.sender_id = auth.uid() OR m.receiver_id = auth.uid())
      )
    )
  );

DROP POLICY IF EXISTS chat_media_insert_owner ON storage.objects;
CREATE POLICY chat_media_insert_owner
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'chat_media'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS chat_media_update_owner ON storage.objects;
CREATE POLICY chat_media_update_owner
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'chat_media'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'chat_media'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS chat_media_delete_owner ON storage.objects;
CREATE POLICY chat_media_delete_owner
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'chat_media'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- 8. Supabase Realtime Publication (messages & call_history)
ALTER TABLE public.messages REPLICA IDENTITY FULL;
ALTER TABLE public.call_history REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'messages'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.messages;
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'call_history'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.call_history;
    END IF;
  END IF;
END
$$;

-- ============================================================================
-- 9. Group Chat with Auto-Translate (groups, group_members, group_messages)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  avatar_url text,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.group_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role text NOT NULL DEFAULT 'member' CHECK (role IN ('admin', 'member')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (group_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.group_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  content text NOT NULL DEFAULT '',
  type text NOT NULL DEFAULT 'text'
    CHECK (type IN ('text', 'image', 'audio', 'file', 'location', 'contact', 'system')),
  media_url text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_group_members_user
  ON public.group_members (user_id);

CREATE INDEX IF NOT EXISTS idx_group_members_group
  ON public.group_members (group_id);

CREATE INDEX IF NOT EXISTS idx_group_messages_group_time
  ON public.group_messages (group_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.is_group_member(target_group_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members gm
    WHERE gm.group_id = target_group_id
      AND gm.user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_group_admin(target_group_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members gm
    WHERE gm.group_id = target_group_id
      AND gm.user_id = auth.uid()
      AND gm.role = 'admin'
  );
$$;

ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS groups_select_member ON public.groups;
CREATE POLICY groups_select_member
  ON public.groups
  FOR SELECT
  TO authenticated
  USING (public.is_group_member(id) OR created_by = auth.uid());

DROP POLICY IF EXISTS groups_insert_creator ON public.groups;
CREATE POLICY groups_insert_creator
  ON public.groups
  FOR INSERT
  TO authenticated
  WITH CHECK (created_by = auth.uid());

DROP POLICY IF EXISTS groups_update_admin ON public.groups;
CREATE POLICY groups_update_admin
  ON public.groups
  FOR UPDATE
  TO authenticated
  USING (public.is_group_admin(id) OR created_by = auth.uid())
  WITH CHECK (public.is_group_admin(id) OR created_by = auth.uid());

DROP POLICY IF EXISTS groups_delete_admin ON public.groups;
CREATE POLICY groups_delete_admin
  ON public.groups
  FOR DELETE
  TO authenticated
  USING (public.is_group_admin(id) OR created_by = auth.uid());

DROP POLICY IF EXISTS group_members_select_member ON public.group_members;
CREATE POLICY group_members_select_member
  ON public.group_members
  FOR SELECT
  TO authenticated
  USING (public.is_group_member(group_id));

DROP POLICY IF EXISTS group_members_insert_allowed ON public.group_members;
CREATE POLICY group_members_insert_allowed
  ON public.group_members
  FOR INSERT
  TO authenticated
  WITH CHECK (
    user_id = auth.uid()
    OR public.is_group_admin(group_id)
    OR EXISTS (
      SELECT 1 FROM public.groups g
      WHERE g.id = group_id AND g.created_by = auth.uid()
    )
  );

DROP POLICY IF EXISTS group_members_delete_allowed ON public.group_members;
CREATE POLICY group_members_delete_allowed
  ON public.group_members
  FOR DELETE
  TO authenticated
  USING (user_id = auth.uid() OR public.is_group_admin(group_id));

DROP POLICY IF EXISTS group_messages_select_member ON public.group_messages;
CREATE POLICY group_messages_select_member
  ON public.group_messages
  FOR SELECT
  TO authenticated
  USING (public.is_group_member(group_id));

DROP POLICY IF EXISTS group_messages_insert_member ON public.group_messages;
CREATE POLICY group_messages_insert_member
  ON public.group_messages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_group_member(group_id)
    AND sender_id = auth.uid()
  );

DROP POLICY IF EXISTS group_messages_update_allowed ON public.group_messages;
CREATE POLICY group_messages_update_allowed
  ON public.group_messages
  FOR UPDATE
  TO authenticated
  USING (sender_id = auth.uid() OR public.is_group_admin(group_id))
  WITH CHECK (sender_id = auth.uid() OR public.is_group_admin(group_id));

DROP POLICY IF EXISTS group_messages_delete_allowed ON public.group_messages;
CREATE POLICY group_messages_delete_allowed
  ON public.group_messages
  FOR DELETE
  TO authenticated
  USING (sender_id = auth.uid() OR public.is_group_admin(group_id));

ALTER TABLE public.group_messages REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'group_messages'
    ) THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.group_messages;
    END IF;
  END IF;
END
$$;
