import { createClient } from 'npm:@supabase/supabase-js@2';

// Sends one notification row as a Firebase push to every phone of its user.
// Needs the secret FCM_SERVICE_ACCOUNT (the Firebase service-account JSON).
const b64 = (b: ArrayBuffer | string) => {
  const s = typeof b === 'string' ? new TextEncoder().encode(b) : new Uint8Array(b);
  return btoa(String.fromCharCode(...s)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
};

async function accessToken(sa: any): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const head = b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = b64(JSON.stringify({
    iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${head}.${claim}`));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claim}.${b64(sig)}` }),
  });
  const j = await res.json();
  if (!j.access_token) throw new Error('Google sign-in failed: ' + JSON.stringify(j));
  return j.access_token;
}

Deno.serve(async (req) => {
  try {
    const { id } = await req.json();
    const saRaw = Deno.env.get('FCM_SERVICE_ACCOUNT');
    if (!saRaw) return new Response('FCM_SERVICE_ACCOUNT secret is missing: add it in Edge Functions > Secrets', { status: 200 });
    if (!id) return new Response('no id', { status: 200 });
    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    // Claim the row: it is pushed only once, however often this is called.
    const { data: n } = await db.from('notifications').update({ pushed_at: new Date().toISOString() })
      .eq('id', id).is('pushed_at', null).select('user_id,title,body,type,related_id').maybeSingle();
    if (!n) return new Response('skipped', { status: 200 });

    const { data: tokens } = await db.from('device_tokens').select('token').eq('user_id', n.user_id);
    if (!tokens?.length) return new Response('no devices', { status: 200 });

    const sa = JSON.parse(saRaw);
    const bearer = await accessToken(sa);
    const results: string[] = [];
    for (const { token } of tokens) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: 'POST', headers: { Authorization: `Bearer ${bearer}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: {
          token,
          notification: { title: n.title, body: n.body },
          data: { type: String(n.type ?? ''), related_id: String(n.related_id ?? '') },
          android: { priority: 'HIGH', notification: { channel_id: 'homecrave_default', sound: 'default' } },
        } }),
      });
      results.push(String(r.status));
      if (r.status === 404 || r.status === 400) {
        const body = await r.text();
        if (body.includes('UNREGISTERED') || body.includes('INVALID_ARGUMENT')) await db.from('device_tokens').delete().eq('token', token);
      }
    }
    return new Response('sent ' + results.join(','), { status: 200 });
  } catch (e) {
    return new Response(String(e), { status: 200 });
  }
});
