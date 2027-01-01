-- Üyelik başlangıç / bitiş tarihi ve "bitişe X gün kala" bildirimleri.
-- Tekrar çalıştırılması güvenlidir.

-- 1) Üyelik tarihleri (isteğe bağlı; mevcut üyelerde boş kalır)
ALTER TABLE public.members
  ADD COLUMN IF NOT EXISTS membership_start_date DATE,
  ADD COLUMN IF NOT EXISTS membership_end_date DATE;

ALTER TABLE public.members DROP CONSTRAINT IF EXISTS members_membership_dates_check;
ALTER TABLE public.members ADD CONSTRAINT members_membership_dates_check
  CHECK (membership_end_date >= membership_start_date);

CREATE INDEX IF NOT EXISTS members_membership_end_date_idx
  ON public.members (membership_end_date)
  WHERE membership_end_date IS NOT NULL;

-- 2) Her kullanıcı kaç gün kala bildirim alacağını kendisi seçer.
--    0 = bitiş günü. Boş dizi = bildirim kapalı. Varsayılan: 7 gün kala.
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS membership_reminder_days INTEGER[] NOT NULL DEFAULT '{7}';

-- 3) Aynı hatırlatmanın iki kez gitmesini önleyen kayıt.
--    RLS açık ve policy yok: yalnızca service role erişebilir.
CREATE TABLE IF NOT EXISTS public.membership_reminder_log (
  member_id   UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  end_date    DATE NOT NULL,
  days_before INTEGER NOT NULL,
  sent_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (member_id, user_id, end_date, days_before)
);
ALTER TABLE public.membership_reminder_log ENABLE ROW LEVEL SECURITY;

-- 4) Bugün gönderilecek hatırlatmaları tek seferde ayırır ve döndürür.
--    Salon sahibi/admin tüm üyeleri, eğitmen yalnızca kendi üyelerini alır.
CREATE OR REPLACE FUNCTION public.claim_membership_reminders()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  WITH today AS (
    SELECT (now() AT TIME ZONE 'Europe/Istanbul')::date AS d
  ),
  claimed AS (
    INSERT INTO membership_reminder_log (member_id, user_id, end_date, days_before)
    SELECT m.id, p.id, m.membership_end_date, m.membership_end_date - today.d
    FROM today
    JOIN members m ON m.membership_end_date >= today.d AND m.is_active
    JOIN profiles p
      ON p.organization_id = m.organization_id
     AND (p.role::text IN ('owner', 'admin')
          OR (p.role::text = 'trainer' AND p.id = m.trainer_id))
    WHERE (m.membership_end_date - today.d) = ANY (p.membership_reminder_days)
    ON CONFLICT DO NOTHING
    RETURNING member_id, user_id, end_date, days_before
  ),
  grouped AS (
    SELECT c.user_id, c.end_date, c.days_before,
           jsonb_agg(c.member_id ORDER BY m.name) AS member_ids,
           jsonb_agg(m.name ORDER BY m.name) AS member_names
    FROM claimed c
    JOIN members m ON m.id = c.member_id
    GROUP BY c.user_id, c.end_date, c.days_before
  )
  SELECT COALESCE(jsonb_agg(to_jsonb(grouped)), '[]'::jsonb) FROM grouped;
$$;

REVOKE ALL ON FUNCTION public.claim_membership_reminders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_membership_reminders() TO service_role;

-- 5) Her gün 10:00'da (Türkiye) gönder. 11:00 ve 12:00 çalışmaları yalnızca
--    gönderilemeyenleri tekrar dener.
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;

SELECT cron.schedule(
  'send-membership-reminders',
  '0 7-9 * * *',
  $$
  SELECT net.http_post(
    url := 'https://hrywsorgjitwedsnlbyp.supabase.co/functions/v1/send-membership-reminders',
    headers := '{"Content-Type": "application/json"}'::jsonb,
    body := '{}'::jsonb
  );
  $$
);

-- API'nin yeni kolonları hemen görmesi için
NOTIFY pgrst, 'reload schema';
