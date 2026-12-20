// RSVP for a family invitation: records attendance and the missing profile data a relative sends.
// Public endpoint (no login). Everything is validated here; profile data is only stored on the
// response and reaches the family tree after an admin approves it in the dashboard.
// Deploy with "Verify JWT" turned off (it is called by visitors who are not signed in).
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });
const toLatin = (s: string) => s.replace(/[٠-٩]/g, d => String(d.charCodeAt(0) - 0x0660)).replace(/[۰-۹]/g, d => String(d.charCodeAt(0) - 0x06F0));

function normPhone(v: unknown): string | null | 'bad' {
  if (v == null || v === '') return null;
  let d = toLatin(String(v)).replace(/\D/g, '');
  if (d.startsWith('00966')) d = d.slice(5);
  else if (d.startsWith('966')) d = d.slice(3);
  if (d.length === 9 && d.startsWith('5')) d = '0' + d;
  return /^05\d{8}$/.test(d) ? d : 'bad';
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method not allowed' }, 405);
  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: 'طلب غير صالح' }, 400); }

  const slug = String(body.slug || '').slice(0, 20);
  const pid = Number(body.person_id);
  const status = ['yes', 'no', 'maybe'].includes(String(body.status)) ? String(body.status) : null;
  if (!slug || !Number.isInteger(pid) || pid <= 0 || !status) return json({ error: 'بيانات ناقصة' }, 400);

  const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  const { data: chk, error: e1 } = await sb.rpc('invite_check', { p_slug: slug, p_person: pid });
  if (e1) return json({ error: 'تعذّر التحقق من الدعوة' }, 500);
  if (!chk?.ok) return json({ error: chk?.error || 'الدعوة غير متاحة' }, 400);

  const phone = normPhone(body.phone);
  if (phone === 'bad') return json({ error: 'رقم الجوال غير صحيح، اكتبه بهذا الشكل: 05XXXXXXXX' }, 400);
  let birth: number | null = null;
  if (body.birth_year != null && body.birth_year !== '') {
    birth = Number(toLatin(String(body.birth_year)));
    const y = new Date().getFullYear();
    if (!Number.isInteger(birth) || birth < 1930 || birth > y - 3) return json({ error: 'سنة الميلاد غير منطقية' }, 400);
  }
  const note = body.note ? String(body.note).trim().slice(0, 300) || null : null;

  const { data: prev } = await sb.from('invitation_responses').select('*').eq('invitation_id', chk.inv_id).eq('person_id', pid).maybeSingle();
  if (prev && Date.now() - new Date(prev.updated_at).getTime() < 5000) return json({ error: 'لحظة، حاول مرة ثانية بعد ثوانٍ' }, 429);

  let photo: string | null = null;
  if (typeof body.photo === 'string' && body.photo.startsWith('data:image/jpeg;base64,')) {
    const b64 = body.photo.slice('data:image/jpeg;base64,'.length);
    let bytes: Uint8Array;
    try { bytes = Uint8Array.from(atob(b64), c => c.charCodeAt(0)); } catch { return json({ error: 'الصورة غير صالحة' }, 400); }
    if (bytes.length > 600_000) return json({ error: 'الصورة كبيرة جدًا' }, 400);
    if (bytes[0] !== 0xFF || bytes[1] !== 0xD8) return json({ error: 'الصورة غير صالحة' }, 400);
    const path = `people/inv${chk.inv_id}-p${pid}-${crypto.randomUUID().slice(0, 8)}.jpg`;
    const { error: e2 } = await sb.storage.from('photos').upload(path, bytes, { contentType: 'image/jpeg', upsert: false, cacheControl: '31536000' });
    if (e2) return json({ error: 'تعذّر رفع الصورة' }, 500);
    photo = path;
  }

  const merged = {
    phone: phone ?? prev?.phone ?? null,
    birth_year: birth ?? prev?.birth_year ?? null,
    photo_path: photo ?? prev?.photo_path ?? null,
  };
  const hasNew = phone != null || birth != null || photo != null;
  const row = {
    invitation_id: chk.inv_id, person_id: pid, status, note: note ?? prev?.note ?? null, ...merged,
    data_state: hasNew ? 'pending' : (prev?.data_state ?? (merged.phone || merged.birth_year || merged.photo_path ? 'pending' : 'none')),
    updated_at: new Date().toISOString(),
  };
  const { error: e3 } = await sb.from('invitation_responses').upsert(row, { onConflict: 'invitation_id,person_id' });
  if (e3) return json({ error: 'تعذّر حفظ الرد' }, 500);

  const act = status === 'yes' ? 'أكّد حضوره في' : status === 'no' ? 'اعتذر عن' : 'لم يقرر بعد بخصوص';
  await sb.from('audit_log').insert({ actor_name: chk.label, action: (prev ? 'غيّر رده: ' : '') + act, target: chk.title, person_id: pid, kind: status === 'no' ? 'no' : 'ok' });
  return json({ ok: true, status });
});
