-- Bitiş tarihi girilince/değişince gönderimi hemen başlat (10:00-21:00 Türkiye).
-- Bu saatlerin dışında zamanlanmış görev sabah 10:00'da gönderir.
CREATE OR REPLACE FUNCTION public.notify_membership_end_date_changed()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF extract(hour FROM now() AT TIME ZONE 'Europe/Istanbul') BETWEEN 10 AND 20 THEN
    PERFORM net.http_post(
      url := 'https://hrywsorgjitwedsnlbyp.supabase.co/functions/v1/send-membership-reminders',
      headers := '{"Content-Type": "application/json"}'::jsonb,
      body := '{}'::jsonb
    );
  END IF;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  -- Bildirim sorunu üye kaydını engellemesin; zamanlanmış görev yeniden dener
  RAISE WARNING 'membership reminder trigger failed: %', SQLERRM;
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_membership_end_date_changed() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS membership_end_date_inserted ON public.members;
CREATE TRIGGER membership_end_date_inserted
  AFTER INSERT ON public.members
  FOR EACH ROW WHEN (NEW.membership_end_date IS NOT NULL)
  EXECUTE FUNCTION public.notify_membership_end_date_changed();

DROP TRIGGER IF EXISTS membership_end_date_updated ON public.members;
CREATE TRIGGER membership_end_date_updated
  AFTER UPDATE ON public.members
  FOR EACH ROW WHEN (NEW.membership_end_date IS NOT NULL
                     AND NEW.membership_end_date IS DISTINCT FROM OLD.membership_end_date)
  EXECUTE FUNCTION public.notify_membership_end_date_changed();
