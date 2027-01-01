-- 10:00-20:50 (Türkiye) arası 10 dakikada bir kontrol et; gün içinde girilen tarihler
-- ertesi sabahı beklemesin. Kayıt tablosu sayesinde bildirim yine günde bir kez gider.
SELECT cron.schedule(
  'send-membership-reminders',
  '*/10 7-17 * * *',
  $$
  SELECT net.http_post(
    url := 'https://hrywsorgjitwedsnlbyp.supabase.co/functions/v1/send-membership-reminders',
    headers := '{"Content-Type": "application/json"}'::jsonb,
    body := '{}'::jsonb
  );
  $$
);
