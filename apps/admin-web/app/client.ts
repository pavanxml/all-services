export type Actor = { id: string; name: string; email: string; role: 'admin'; city_id: string | null };
export type City = { id: string; name: string; pins: string[]; center_lat: number; center_lng: number; radius_km: number; dispatch_km: number };
export type Booking = {
  id: string; reference: string; address: string; pin: string; city_id: string; city_name: string; customer_name: string;
  service_name: string; status: string; total_paise: number; version: number; scheduled_at: string;
  assigned_name: string | null; organization_name: string | null;
  order_lines?: { product: string; name: string; quantity: number; variant: string; price: number }[] | null;
};
export type Summary = {
  days: number; openTickets: number; approvedPartners: number; pendingSignups: number;
  activity: { count: number; status: string; day: string; business: number; value: string }[];
};
export type Signup = { id: string; role: 'partner' | 'employee'; name: string; city_name: string; email: string; phone: string; created_at: string };
export type Partner = { user_id: string; business_name: string; name: string; city_name: string; status: string; note: string | null };
export type Ticket = { id: string; subject: string; message: string; opened_by: string; status: string; reference: string | null };
export type Audit = { id: string; action: string; resource_type: string; city_id: string | null; created_at: string; actor_name: string | null };
export type Assignee = { id: string; name: string; role: string; distance_km: number | null };
export const api = (process.env.NEXT_PUBLIC_API_URL ?? 'http://127.0.0.1:4100').replace(/\/$/, '') + '/v1';

export class RequestError extends Error {
  constructor(message: string, readonly status: number) { super(message); }
}

export async function request<T>(path: string, token?: string, method = 'GET', body?: unknown): Promise<T> {
  const response = await fetch(api + path, {
    method, cache: 'no-store', signal: AbortSignal.timeout(75000),
    headers: { ...(token ? { Authorization: 'Bearer ' + token } : {}), ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (response.status === 204) return undefined as T;
  const data = await response.json().catch(() => null);
  if (!response.ok) throw new RequestError(Array.isArray(data?.message) ? data.message.join(' · ') : data?.message ?? 'Request failed', response.status);
  return data as T;
}

export async function subscribe(token: string, signal: AbortSignal, updated: () => void) {
  let cursor = '0';
  while (!signal.aborted) {
    try {
      const response = await fetch(api + '/events/bookings?after=' + cursor, { signal, headers: { Authorization: 'Bearer ' + token } });
      if (response.status === 401) return;
      if (response.ok && response.body) {
        const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
        let pending = '';
        try {
          while (true) {
            const { done, value } = await reader.read();
            if (done) break;
            pending += value;
            const records = pending.split('\n\n');
            pending = records.pop() ?? '';
            let changed = false;
            for (const record of records) {
              const id = /^id: (\d+)/m.exec(record)?.[1];
              if (id) { cursor = id; changed = true; }
            }
            if (changed) updated();
          }
        } finally { reader.releaseLock(); }
      }
    } catch {
      if (signal.aborted) return;
    }
    await new Promise((resolve) => setTimeout(resolve, 4000));
  }
}

export const money = (paise: number) => new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 2, minimumFractionDigits: 0 }).format(paise / 100);
export const dateTime = (date: string) => new Intl.DateTimeFormat('en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' }).format(new Date(date));
export const label = (value: string) => value.replaceAll('_', ' ').replace(/\b\w/g, (char) => char.toUpperCase());
