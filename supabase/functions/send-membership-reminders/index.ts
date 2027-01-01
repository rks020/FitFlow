import { createClient } from 'jsr:@supabase/supabase-js@2'
import { JWT } from 'npm:google-auth-library@9'

interface Reminder {
  user_id: string
  end_date: string
  days_before: number
  member_ids: string[]
  member_names: string[]
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

function buildBody({ member_names: names, days_before: days }: Reminder): string {
  const when = days === 0 ? 'bugün bitiyor' : days === 1 ? 'yarın bitiyor' : `${days} gün sonra bitiyor`
  if (names.length === 1) return `${names[0]} adlı üyenin üyeliği ${when}.`
  const shown = names.slice(0, 3).join(', ')
  const rest = names.length - 3
  return rest > 0
    ? `${shown} ve ${rest} üyenin daha üyeliği ${when}.`
    : `${shown} adlı üyelerin üyeliği ${when}.`
}

// Called by pg_cron. The database claims each reminder once, so calling this
// again never sends a reminder that has already been delivered.
Deno.serve(async (_req) => {
  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  )

  const { data, error } = await supabase.rpc('claim_membership_reminders')
  if (error) {
    console.error('claim_membership_reminders failed:', error)
    return json({ error: 'claim failed' }, 500)
  }

  const reminders = (data ?? []) as Reminder[]
  if (reminders.length === 0) return json({ sent: 0 })

  // Give the reminder back so the next run can retry it.
  const release = async (r: Reminder) => {
    const { error } = await supabase
      .from('membership_reminder_log')
      .delete()
      .eq('user_id', r.user_id)
      .eq('end_date', r.end_date)
      .eq('days_before', r.days_before)
      .in('member_id', r.member_ids)
    if (error) console.error('release failed:', error)
  }

  let projectId: string
  let accessToken: string
  try {
    const serviceAccount = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? '{}')
    const jwtClient = new JWT({
      email: serviceAccount.client_email,
      key: serviceAccount.private_key,
      scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
    })
    projectId = serviceAccount.project_id
    const { token } = await jwtClient.getAccessToken()
    if (!token) throw new Error('No Firebase access token')
    accessToken = token
  } catch (e) {
    console.error('Firebase auth failed:', e)
    await Promise.all(reminders.map(release))
    return json({ error: 'firebase auth failed' }, 500)
  }

  const sendToToken = async (token: string, reminder: Reminder): Promise<boolean> => {
    const title = 'Üyelik Bitiyor ⏰'
    const body = buildBody(reminder)
    try {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${accessToken}`,
          },
          body: JSON.stringify({
            message: {
              token,
              notification: { title, body },
              data: { type: 'membership_expiring', title, body },
              android: {
                priority: 'high',
                notification: { channel_id: 'high_importance_channel', sound: 'default' },
              },
              apns: { payload: { aps: { sound: 'default' } } },
            },
          }),
        }
      )
      if (!res.ok) console.error('FCM error:', res.status, await res.text())
      return res.ok
    } catch (e) {
      console.error('FCM request failed:', e)
      return false
    }
  }

  let sent = 0
  let failed = 0

  for (const reminder of reminders) {
    const { data: rows, error: tokenError } = await supabase
      .from('fcm_tokens')
      .select('token')
      .eq('user_id', reminder.user_id)

    if (tokenError) {
      console.error('fcm_tokens query failed:', tokenError)
      await release(reminder)
      failed++
      continue
    }

    const tokens = [...new Set((rows ?? []).map((r) => r.token as string))]
    if (tokens.length === 0) continue // No device; still visible in the app and web panel

    const results = await Promise.all(tokens.map((t) => sendToToken(t, reminder)))
    if (results.some(Boolean)) {
      sent++
    } else {
      await release(reminder)
      failed++
    }
  }

  return json({ sent, failed })
})
