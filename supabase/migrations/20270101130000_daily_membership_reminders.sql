-- Hatırlatma seçilen günde başlar ve bitiş gününe kadar her gün bir kez gider.
-- membership_reminder_days içindeki en büyük değer başlangıç günüdür; boş dizi = kapalı.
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
    WHERE m.membership_end_date - today.d <= (SELECT max(d) FROM unnest(p.membership_reminder_days) AS d)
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
