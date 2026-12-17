'use client';

import { Eye, EyeOff, ArrowDownRight, ArrowRight, ArrowUpRight, CalendarDays, CheckCircle2, ChevronDown, CircleHelp, ClipboardList, Clock3, Headphones, IndianRupee, LayoutDashboard, LogOut, MapPin, Menu, Radio, Search, ShieldCheck, Users, X } from 'lucide-react';
import { FormEvent, ReactNode, useCallback, useEffect, useState } from 'react';
import { Actor, api, Assignee, Audit, Booking, City, dateTime, label, money, Partner, request, RequestError, subscribe, Summary, Signup, Ticket } from './client';
import { Coverage } from './coverage';

const nav = [
  ['Overview', LayoutDashboard], ['Bookings', CalendarDays], ['Signups', Users], ['Providers', ShieldCheck],
  ['Coverage', Radio], ['Support', Headphones], ['Audit log', ClipboardList],
] as const;
type Page = typeof nav[number][0];
type Session = { token: string; user: Actor };
type WorkspaceData = { summary: Summary; items: Booking[]; hasMore: boolean; signups: Signup[]; partners: Partner[]; tickets: Ticket[]; audit: Audit[] };
const empty: WorkspaceData = {
  summary: { days: 7, activity: [], openTickets: 0, approvedPartners: 0, pendingSignups: 0 },
  items: [], hasMore: false, signups: [], partners: [], tickets: [], audit: [],
};

function Brand() {
  return <div className="brand"><img src="/brand.webp" alt="ONECARE" width="56" height="56"/><div>ONECARE<small>Administration</small></div></div>;
}

function Badge({ status }: {status: string}) {
  return <span className={'badge ' + status}><i/>{label(status)}</span>;
}

function Login({ onLogin }: { onLogin: (session: Session) => void }) {
  const [challenge, setChallenge] = useState(false);
  const [visible, setVisible] = useState(false);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      const result = await request<Session | {requiresOtp:true}>('/auth/login', undefined, 'POST', {
        email: String(form.get('email')).trim(), password: form.get('password'), expectedRole: 'admin',
        code: form.get('code') || undefined,
      });
      if ('requiresOtp' in result) setChallenge(true);
      else onLogin(result);
    } catch (error) {
      setError(error instanceof Error ? error.message : 'Could not sign in');
    } finally { setBusy(false); }
  }
  return <main className="login">
    <section className="login-panel">
      <Brand/>
      <div><p className="kicker">SERVICE OPERATIONS</p><h1>Every city.<br/>One workspace.</h1>
      <p>Assign bookings, verify partners and resolve service requests across your cities.</p></div>
      <img className="cityscape" src="/neighbourhood.webp" alt=""/>
    </section>
    <section className="login-form"><div><span className="icon soft"><ShieldCheck size={21}/></span><h2>Admin sign in</h2><p>Use your ONECARE administrator account.</p>
      <form onSubmit={submit}>
        <label>Email address<input required type="email" name="email" autoComplete="username" placeholder="you@example.in"/></label>
        <div className="password"><label htmlFor="password">Password</label><input id="password" required type={visible?'text':'password'} name="password" minLength={12} maxLength={128} autoComplete="current-password" placeholder="Enter password"/>
          <button type="button" className="small-button" aria-label={visible?'Hide password':'Show password'} onClick={()=>setVisible(!visible)}>{visible?<EyeOff size={18}/>:<Eye size={18}/>}</button></div>
        {error && <p role="alert" className="alert">{error}</p>}
        {challenge && <label>Authenticator or recovery code<input required autoFocus name="code" type="password" autoComplete="one-time-code" maxLength={64}/></label>}
        <button className="primary" disabled={busy}>{busy ? 'Connecting…' : 'Sign in'}<ArrowRight size={17}/></button>
      </form></div>
    </section>
  </main>;
}

function Stat({ label: title, value, note, icon, tint }: {
  label: string; value: ReactNode; note: string; icon: ReactNode; tint: string;
}) {
  return <article className="stat"><div className="stat-head"><span className={'icon ' + tint}>{icon}</span><span>{title}</span></div>
    <strong>{value}</strong><p>{note}</p></article>;
}

function Trend({ summary }: { summary: Summary }) {
  const today = new Intl.DateTimeFormat('en-CA', { dateStyle: 'short', timeZone: 'Asia/Kolkata' }).format(new Date());
  const base = new Date(today + 'T00:00:00Z');
  const days = Array.from({ length: summary.days }, (_, index) => {
    const day = new Date(base);
    day.setUTCDate(day.getUTCDate() - summary.days + index + 1);
    const key = day.toISOString().slice(0, 10);
    const activity = summary.activity.filter((row) => row.day === key);
    return { key, label: new Intl.DateTimeFormat('en-IN', { weekday: 'short', timeZone: 'UTC' }).format(day),
      all: activity.reduce((total, row) => total + row.count, 0),
      completed: activity.filter((row) => row.status === 'completed').reduce((total, row) => total + row.count, 0) };
  });
  const top = Math.max(4, Math.ceil(Math.max(...days.map((day) => day.all)) / 4) * 4);
  return <article className="card chart-card">
    <div className="card-title"><div><h2>Booking activity</h2><p>Bookings by creation date · IST</p></div><span className="chart-legend"><i/> Bookings <i/> Completed</span></div>
    <div className="plot" role="img" aria-label={days.map((day) => day.key + ': ' + day.all + ' bookings').join(', ')}>
      <div className="gridlines">{[top, top * 0.75, top * 0.5, top * 0.25, 0].map((value) => <div key={value}><span>{value}</span></div>)}</div>
      <div className="bars">{days.map((day, index) => <div className="day" key={day.key} title={day.key + ' · ' + day.all + ' bookings'}>
        <div className="bar" style={{ height: (day.all / top) * 100 + '%' }}><div style={{ height: (day.completed / Math.max(day.all, 1)) * 100 + '%' }}/></div>
        {(summary.days <= 7 || index % 5 === 0) && <span>{day.label}</span>}
      </div>)}</div>
    </div>
  </article>;
}

function Operations({ summary, go }: { summary: Summary; go: (value: Page) => void }) {
  const dispatched = summary.activity.filter((row) => ['assigned','accepted','in_progress'].includes(row.status)).reduce((count, row) => count + row.count, 0);
  return <article className="card signals">
    <div className="card-title"><div><h2>Operations queue</h2><p>Assignments, support and providers</p></div></div>
    {([
      ['Active assignments', dispatched, 'Bookings', Clock3, 'soft'],
      ['Open support tickets', summary.openTickets, 'Support', CircleHelp, 'peach'],
      ['Pending signups', summary.pendingSignups ?? 0, 'Signups', Users, 'soft'],
      ['Approved providers', summary.approvedPartners, 'Providers', Users, 'mint'],
    ] as const).map(([title, count, page, Icon, tone]) => <button className="queue" key={title} onClick={() => go(page)}>
      <span className={'icon ' + tone}><Icon size={17}/></span><span>{title}<strong>{count}</strong></span><ArrowUpRight size={16}/>
    </button>)}
  </article>;
}

function Table({ bookings, open }: { bookings: Booking[]; open: (booking: Booking) => void }) {
  if (!bookings.length) return <div className="blank">No bookings match this view.</div>;
  return <div className="table-scroll"><table>
    <thead><tr><th>Booking</th><th>Service &amp; customer</th><th>City</th><th>Visit (IST)</th><th>Status</th><th>Amount</th><th aria-label="Details"/></tr></thead>
    <tbody>{bookings.map((booking) => <tr key={booking.id}>
      <td><button className="text-button" onClick={() => open(booking)}>{booking.reference}</button></td>
      <td><strong>{booking.service_name}</strong><small>{booking.customer_name}{booking.organization_name ? ' · ' + booking.organization_name : ''}</small></td>
      <td>{booking.city_name}</td><td>{dateTime(booking.scheduled_at)}</td><td><Badge status={booking.status}/></td><td className="amount">{money(booking.total_paise)}</td>
      <td><button className="small-button" aria-label={'Open ' + booking.reference} onClick={() => open(booking)}><ArrowRight size={17}/></button></td>
    </tr>)}</tbody>
  </table></div>;
}

function Detail({ booking, token, close, changed }: {booking: Booking; token: string; close: () => void; changed: () => void}) {
  const [roster, setRoster] = useState<Assignee[]>([]);
  const [assignee, setAssignee] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (booking.status === 'requested') request<Assignee[]>('/admin/bookings/' + booking.id + '/assignees', token).then(setRoster).catch((value) => setError(value.message));
  }, [booking.id, booking.status, token]);
  async function transition(status: string) {
    setBusy(true);
    setError('');
    try {
      await request('/bookings/' + booking.id + '/status', token, 'PATCH', {
        status, version: booking.version, ...(status === 'assigned' ? { assigneeId: assignee } : {}),
      });
      changed(); close();
    } catch (error) { setError((error as Error).message); } finally { setBusy(false); }
  }
  return <div className="overlay" onClick={close}><section aria-modal="true" role="dialog" aria-label="Booking details" className="modal" onClick={(event) => event.stopPropagation()}>
    <div className="card-title"><div><p className="kicker">{booking.reference}</p><h2>{booking.service_name}</h2></div>
      <button className="small-button" aria-label="Close booking details" onClick={close}><X size={20}/></button></div>
    <Badge status={booking.status}/><dl><dt>Customer</dt><dd>{booking.customer_name}</dd><dt>Address</dt><dd>{booking.address}, {booking.city_name} {booking.pin}</dd>
      <dt>{booking.order_lines ? 'Placed' : 'Scheduled'}</dt><dd>{dateTime(booking.scheduled_at)} IST</dd><dt>Assignee</dt><dd>{booking.assigned_name ?? 'Unassigned'}</dd>
      {booking.order_lines && <><dt>Pilot order</dt><dd>No physical delivery</dd>
        {booking.order_lines.map(line => <div key={line.product + '/' + line.variant} style={{ display: 'contents' }}>
          <dt>{line.quantity} × {line.name}</dt><dd>{line.variant} · {money(line.quantity * line.price)}</dd>
        </div>)}</>}
      <dt>Total</dt><dd>{money(booking.total_paise)}</dd></dl>
    {booking.status === 'requested' && <label>Assign provider or employee<select value={assignee} onChange={(event) => setAssignee(event.target.value)}>
      <option value="">{roster.length ? 'Select assignee' : 'No eligible nearby assignees'}</option>{roster.map((person) => <option key={person.id} value={person.id}>
        {person.name} · {label(person.role)}{person.distance_km === null ? '' : ' · ' + person.distance_km + ' km'}
      </option>)}
    </select><button className="primary" disabled={!assignee || busy} onClick={() => transition('assigned')}>Assign booking</button></label>}
    {['requested','assigned','accepted'].includes(booking.status) &&
      <button className="text-button danger" disabled={busy} onClick={() => { if (window.confirm('Cancel this booking?')) void transition('cancelled'); }}>Cancel booking</button>}
    {error && <p className="alert" role="alert">{error}</p>}
  </section></div>;
}

export default function Dashboard() {
  const [security,setSecurity] = useState(false);
  const [session, setSession] = useState<Session | null>(null);
  const [page, setPage] = useState<Page>('Overview');
  const [city, setCity] = useState('');
  const [days, setDays] = useState(7);
  const [cities, setCities] = useState<City[]>([]);
  const [data, setData] = useState(empty);
  const [filter, setFilter] = useState('');
  const [query, setQuery] = useState('');
  const [bookPage, setBookPage] = useState(1);
  const [revision, setRevision] = useState(0);
  const [booking, setBooking] = useState<Booking | null>(null);
  const [signup, setSignup] = useState<Signup | null>(null);
  const [review, setReview] = useState<Partner | null>(null);
  const [note, setNote] = useState('');
  const [evidence, setEvidence] = useState<{id: string; created_at: string}[]>([]);
  const [error, setError] = useState('');
  const [working, setWorking] = useState(false);
  const [loading, setLoading] = useState(false);
  const [menu, setMenu] = useState(false);
  const refresh = useCallback(() => setRevision((value) => value + 1), []);
  const go = (value: Page) => { setPage(value); setQuery(''); setFilter(''); setBookPage(1); setMenu(false); };

  useEffect(() => {
    if (!session) return;
    const controller = new AbortController();
    void subscribe(session.token, controller.signal, refresh);
    request<City[]>('/cities', session.token).then(setCities).catch(() => setError('Could not load cities'));
    return () => controller.abort();
  }, [session, refresh]);

  useEffect(() => {
    if (!session) return;
    let active = true;
    const token = session.token;
    const scope = city ? '?city=' + city : '';
    const bookingsQuery = new URLSearchParams({ page: String(page === 'Overview' ? 1 : bookPage) });
    if (city) bookingsQuery.set('city', city);
    if (page === 'Bookings' && filter) bookingsQuery.set('status', filter);
    const tasks: Promise<Partial<WorkspaceData>>[] = [];
    if (page === 'Overview') tasks.push(request<Summary>('/admin/summary?' + (city ? 'city=' + city + '&' : '') + 'days=' + days, token).then((summary) => ({ summary })));
    if (page === 'Overview' || page === 'Bookings') tasks.push(request<{items: Booking[]; hasMore: boolean}>('/bookings?' + bookingsQuery, token));
    if (page === 'Signups') tasks.push(request<Signup[]>('/admin/signups' + scope, token).then((signups) => ({ signups })));
    if (page === 'Providers') tasks.push(request<Partner[]>('/admin/partners' + scope, token).then((partners) => ({ partners })));
    if (page === 'Support') tasks.push(request<Ticket[]>('/support' + scope, token).then((tickets) => ({ tickets })));
    if (page === 'Audit log') tasks.push(request<Audit[]>('/admin/audit', token).then((audit) => ({ audit })));
    setLoading(true);
    setError('');
    Promise.all(tasks).then((items) => {
      if (active) setData((current) => Object.assign({}, current, ...items));
    }).catch((value) => {
      if (!active) return;
      if (value instanceof RequestError && value.status === 401) setSession(null);
      else setError(value.message ?? 'Could not load the workspace');
    }).finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
  }, [session, page, city, days, bookPage, filter, revision]);

  const activeId = booking?.id;
  useEffect(() => {
    if (!activeId || !session) return;
    let current = true;
    request<Booking>('/bookings/' + activeId, session.token).then(item => {
      if (current) setBooking(previous => previous?.id === item.id && item.version > previous.version ? item : previous);
    }).catch(value => { if (current) setError(value.message); });
    return () => { current = false; };
  }, [revision, activeId, session]);

  const logout = async () => {
    if (!session) return;
    try { await request('/auth/logout', session.token, 'POST'); } finally {
      setSecurity(false); setSession(null); setData(empty); setBooking(null); setReview(null); setSignup(null); setCity(''); go('Overview');
    }
  };
  if (!session) return <Login onLogin={setSession}/>;
  const total = data.summary.activity.reduce((count, row) => count + row.count, 0);
  const pending = data.summary.activity.filter((row) => row.status === 'requested').reduce((count, row) => count + row.count, 0);
  const completed = data.summary.activity.filter((row) => row.status === 'completed');
  const value = completed.reduce((count, row) => count + Number(row.value), 0);
  const finished = completed.reduce((count, row) => count + row.count, 0);
  const displayed = data.items.filter((item) => [item.service_name,item.customer_name,item.reference].join(' ').toLowerCase().includes(query.trim().toLowerCase()));
  const cityLabel = cities.find((item) => item.id === (city || session.user.city_id))?.name ?? 'All cities';
  const coverageCity = cities.find((item) => item.id === (city || session.user.city_id)) ?? cities[0];
  return <div className="shell">
    {menu && <button className="dismiss" aria-label="Close navigation" onClick={()=>setMenu(false)}/>}
    <aside className={'sidebar ' + (menu ? 'shown' : '')}>
      <Brand/><p className="nav-label">WORKSPACE</p>
      <nav aria-label="Administration">{nav.map(([item, Icon]) => <button className={page === item ? 'selected' : ''} key={item} onClick={() => go(item)}><Icon size={19}/>{item}</button>)}</nav>
      <div className="sidebar-footer"><div className="environment"><span className="signal"/> {session.user.name}</div>
        <button onClick={()=>{setMenu(false);setSecurity(true);}}><ShieldCheck size={18}/> Account security</button>
        <button onClick={logout}><LogOut size={18}/> Sign out</button></div>
    </aside>
    <main className="main">
      <header className="topbar"><button className="small-button menu-button" aria-label="Toggle navigation" onClick={() => setMenu(!menu)}><Menu size={22}/></button>
        <div className="crumb">Workspace <span>/</span> <strong>{page}</strong></div>
        <div className="top-right"><span className="city-indicator"><MapPin size={15}/>{cityLabel}</span>
          <span className="avatar" title={session.user.name}>{session.user.name.split(' ').slice(0, 2).map((word) => word[0]).join('')}</span></div>
      </header>
      <section className="main-content">
        <div className="heading">
          <div><p className="kicker">MARKETPLACE ADMIN</p><h1>{page === 'Overview' ? 'Operations overview' : page}</h1>
            <p>{({ Overview: 'Monitor bookings and manage activity across your service cities.', Bookings: 'Review appointments and assign incoming requests.',
              Signups: 'Verify the identity and work city of each applicant before granting access.',
              Providers: 'Review partner profiles and verification evidence.', Support: 'Read customer and staff cases and resolve open requests.',
              Coverage: 'Set the service area and nearby worker dispatch radius for each city.',
              'Audit log': 'Recent changes made across your authorized workspace.' })[page]}</p></div>
          <div className="filters">
            {page === 'Signups' && <button className="secondary" disabled={loading || working} onClick={refresh}>Refresh</button>}
            {page !== 'Audit log' && <label className="filter"><MapPin size={15}/><select aria-label="City" value={city} onChange={(event) => { setCity(event.target.value); setBookPage(1); }}>
              <option value="">{session.user.city_id ? cityLabel : page === 'Coverage' ? (cities[0]?.name ?? 'Choose city') : 'All cities'}</option>
              {cities.filter((item) => !session.user.city_id).map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
            </select><ChevronDown size={14}/></label>}
            {page === 'Overview' && <label className="filter"><CalendarDays size={15}/><select aria-label="Time period" value={days} onChange={(event) => setDays(Number(event.target.value))}>
              <option value={7}>Last 7 days</option><option value={14}>Last 14 days</option><option value={30}>Last 30 days</option>
            </select><ChevronDown size={14}/></label>}
          </div>
        </div>
        {error && <p role="alert" className="alert">{error} <button className="text-button" onClick={refresh}>Retry</button></p>}
        {loading && <div className="load-line" role="status" aria-label="Loading workspace"/>}
        {page === 'Overview' && <>
          <div className="stats">
            <Stat label="Total bookings" value={total} note={'Last ' + days + ' days'} icon={<CalendarDays size={18}/>} tint="soft"/>
            <Stat label="Awaiting dispatch" value={pending} note="Requested bookings" icon={<Clock3 size={18}/>} tint="peach"/>
            <Stat label="Completed" value={finished} note="Services delivered" icon={<CheckCircle2 size={18}/>} tint="mint"/>
            <Stat label="Completed value" value={money(value)} note="Booking totals incl. GST" icon={<IndianRupee size={18}/>} tint="blue"/>
          </div>
          <div className="overview-grid"><Trend summary={data.summary}/><Operations summary={data.summary} go={go}/></div>
        </>}
        {(page === 'Bookings' || page === 'Overview') && <article className="card booking-card">
          <div className="card-title"><div><h2>{page === 'Overview' ? 'Recent bookings' : 'Booking directory'}</h2><p>{page === 'Overview' ? 'Latest requests and appointments' : 'Filter by booking status or search the current page'}</p></div>
            {page === 'Overview' ? <button className="text-button" onClick={() => go('Bookings')}>View all <ArrowRight size={15}/></button> :
              <div className="filters"><label className="search"><Search size={16}/><input aria-label="Search bookings" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search bookings"/></label>
                <label className="filter"><select aria-label="Booking status" value={filter} onChange={(event) => { setFilter(event.target.value); setBookPage(1); }}>
                  <option value="">All statuses</option>{['requested','assigned','accepted','in_progress','completed','cancelled'].map((status) => <option key={status} value={status}>{label(status)}</option>)}
                </select><ChevronDown size={14}/></label></div>}
          </div>
          <Table bookings={page === 'Overview' ? displayed.slice(0, 6) : displayed} open={setBooking}/>
          {page === 'Bookings' && (data.hasMore || bookPage > 1) && <div className="pager"><button disabled={bookPage === 1} onClick={() => setBookPage(bookPage - 1)}>Previous</button><span>Page {bookPage}</span><button disabled={!data.hasMore} onClick={() => setBookPage(bookPage + 1)}>Next</button></div>}
        </article>}
        {page === 'Signups' && !loading && !error && <div className="stack">
          {data.signups.length === 100 && <p>Showing the oldest 100 applications. Review these to see more.</p>}
          {data.signups.length ? data.signups.map((item) => <article className="card item" key={item.id}>
            <span className="icon soft"><Users size={20}/></span>
            <div><h2>{item.name}</h2><p>{item.role === 'partner' ? 'Service Partner' : 'Employee'} · {item.city_name}</p></div>
            <span>{dateTime(item.created_at)}</span>
            <button className="text-button" onClick={() => setSignup(item)}>Review signup <ArrowUpRight size={15}/></button>
          </article>) : <div className="card blank">All caught up. No signups are waiting for review.</div>}
        </div>}
        {page === 'Providers' && <div className="stack">{data.partners.length ? data.partners.map((item) => <article className="card item" key={item.user_id}>
          <span className="icon soft"><Users size={20}/></span><div><h2>{item.business_name}</h2><p>{item.name} · {item.city_name}</p></div>
          <Badge status={item.status}/><button className="text-button" onClick={() => {
            setReview(item); setNote(''); setEvidence([]); setError('');
            request<typeof evidence>('/admin/partners/' + item.user_id + '/evidence', session.token).then(setEvidence).catch((value) => setError(value.message));
          }}>Review <ArrowUpRight size={15}/></button>
        </article>) : <div className="card blank">No partner profiles to display.</div>}</div>}
        {page === 'Support' && <div className="stack">{data.tickets.length ? data.tickets.map((item) => <article className="card item" key={item.id}>
          <span className="icon peach"><Headphones size={20}/></span><div><h2>{item.subject}</h2><p>{item.opened_by}{item.reference ? ' · ' + item.reference : ''}</p><p>{item.message}</p></div>
          <Badge status={item.status}/>{item.status === 'open' && <button disabled={working} className="text-button" onClick={async () => {
            setWorking(true); try { await request('/support/' + item.id + '/resolve', session.token, 'PATCH'); refresh(); }
            catch (value) { setError((value as Error).message); } finally { setWorking(false); }
          }}>Resolve <CheckCircle2 size={15}/></button>}
        </article>) : <div className="card blank">No support tickets to display.</div>}</div>}
        {page === 'Audit log' && <article className="card table-scroll">{data.audit.length ? <table><thead><tr><th>Action</th><th>Resource</th><th>Actor</th><th>Time (IST)</th></tr></thead>
          <tbody>{data.audit.map((item) => <tr key={item.id}><td>{item.action}</td><td>{item.resource_type}</td><td>{item.actor_name ?? 'System'}</td><td>{dateTime(item.created_at)}</td></tr>)}</tbody>
        </table> : <div className="blank">No activity to display.</div>}</article>}
        {page === 'Coverage' && coverageCity && <Coverage key={coverageCity.id} city={coverageCity} token={session.token}
          saved={(item) => setCities((current) => current.map((city) => city.id === item.id ? item : city))}/>}
      </section>
    </main>
    {security && <Authenticator token={session.token} close={()=>setSecurity(false)}/>}
    {booking && <Detail key={booking.id + booking.version} booking={booking} token={session.token} close={() => setBooking(null)} changed={refresh}/>}
    {signup && <div className="overlay"><section className="modal" role="dialog" aria-modal="true" aria-label="Review signup">
      <div className="card-title"><h2>{signup.name}</h2>
        <button className="small-button" disabled={working} aria-label="Close signup" onClick={() => {setSignup(null); refresh();}}><X size={20}/></button>
      </div>
      <dl>
        <dt>Role</dt><dd>{signup.role === 'partner' ? 'Service Partner' : 'Employee'}</dd>
        <dt>City</dt><dd>{signup.city_name}</dd>
        <dt>Email</dt><dd>{signup.email}</dd>
        <dt>Phone</dt><dd>{signup.phone}</dd>
      </dl>
      <p>Contact details are self-reported. Approval enables sign-in. {signup.role === 'partner' && 'Business verification is still required before dispatch.'} Declining is final.</p>
      {error && <p className="alert" role="alert">{error}</p>}
      <div className="filters">{(['rejected','approved'] as const).map((decision) =>
        <button key={decision} disabled={working} className={decision === 'approved' ? 'primary' : 'secondary'} onClick={async () => {
          setWorking(true);
          try { await request('/admin/signups/' + signup.id, session.token, 'PATCH', { decision }); setSignup(null); refresh(); }
          catch (value) { setError((value as Error).message); } finally { setWorking(false); }
        }}>{decision === 'approved' ? 'Approve account' : 'Decline'}</button>)}</div>
    </section></div>}
    {review && <div className="overlay" onClick={() => setReview(null)}><section className="modal" role="dialog" aria-modal="true" aria-label="Review provider" onClick={(event) => event.stopPropagation()}>
      <div className="card-title"><h2>{review.business_name}</h2><button className="small-button" aria-label="Close provider review" onClick={() => setReview(null)}><X size={20}/></button></div>
      <Badge status={review.status}/><p>{review.note}</p>
      {evidence.length > 0 && <div><h3>Submitted documents</h3>{evidence.map((item) => <button className="text-button" key={item.id} onClick={async () => {
        try {
          const response = await fetch(api + '/admin/evidence/' + item.id + '/download', { headers: { Authorization: 'Bearer ' + session.token } });
          if (!response.ok) throw new Error('Could not download document');
          const url = URL.createObjectURL(await response.blob());
          const anchor = document.createElement('a'); anchor.href = url; anchor.download = 'onecare-evidence.pdf'; anchor.click();
          setTimeout(() => URL.revokeObjectURL(url), 1000);
        } catch (value) { setError((value as Error).message); }
      }}>{dateTime(item.created_at)} <ArrowDownRight size={15}/></button>)}</div>}
      {review.status === 'pending' && <label>Review note<textarea value={note} onChange={(event) => setNote(event.target.value)} maxLength={300}/>
        <div className="filters">{(['approved','rejected'] as const).map((decision) => <button key={decision} disabled={note.trim().length < 5 || working}
          className={decision === 'approved' ? 'primary' : 'secondary'} onClick={async () => {
            setWorking(true);
            try { await request('/admin/partners/' + review.user_id, session.token, 'PATCH', { decision, note: note.trim() }); setReview(null); refresh(); }
            catch (value) { setError((value as Error).message); } finally { setWorking(false); }
          }}>{decision === 'approved' ? 'Approve' : 'Reject'}</button>)}</div></label>}
      {error && <p className="alert" role="alert">{error}</p>}
    </section></div>}
  </div>;
}

function Authenticator({token,close}:{token:string;close:()=>void}) {
  const [factor,setFactor]=useState<{enabled:boolean;remaining:number;recovered:boolean}>();
  const [secret,setSecret]=useState('');
  const [codes,setCodes]=useState<string[]>([]);
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState('');
  useEffect(()=>{
    request<NonNullable<typeof factor>>('/auth/factor',token).then(setFactor).catch(e=>setError(e.message));
  },[token]);
  useEffect(()=>{
    if (!secret) return;
    const timer=setTimeout(()=>{setSecret('');setError('Your setup key expired. Please start again.');},600000);
    return ()=>clearTimeout(timer);
  },[secret]);
  async function submit(event:FormEvent<HTMLFormElement>){
    event.preventDefault();
    const form=event.currentTarget;
    const values=new FormData(form);
    setBusy(true);setError('');
    try{
      if(!secret){
        const result=await request<{secret:string}>('/auth/factor/setup',token,'POST',{
          password:values.get('password'),code:values.get('code')||undefined});
        form.reset();setSecret(result.secret);
      } else {
        const result=await request<{recoveryCodes:string[]}>('/auth/factor/confirm',token,'POST',{code:values.get('code')});
        form.reset();setCodes(result.recoveryCodes);setSecret('');
      }
    }catch(e){setError(e instanceof Error?e.message:'Unable to update security');}
    finally{setBusy(false);}
  }
  return <div className="overlay"><section className="modal" role="dialog" aria-modal="true" aria-label="Account security">
    <h2>Two-step sign-in</h2>
    {codes.length>0?<><p>Save these recovery codes privately. Each works once. Other devices have been signed out.</p>
      <code className="private-codes">{codes.join('\n')}</code></>:
    factor && <form className="factor" onSubmit={submit} key={secret?'verify':'setup'}>
      {secret?<><p>Add ONECARE to your authenticator with this time-based key. It expires in 10 minutes.</p>
        <code className="private-codes">{secret}</code></>:<>
        <p>{factor.enabled?'Enabled · '+factor.remaining+' recovery codes left. A replacement invalidates your old key and codes.':'Protect your account with a free authenticator app.'}</p>
        <label>Current password<input required name="password" type="password" autoComplete="current-password"/></label></>}
      {(secret||factor.enabled&&!factor.recovered)&&<label>{secret?'New 6-digit code':'Current OTP or recovery code'}
        <input name="code" required type="password" autoComplete="one-time-code" maxLength={64}/></label>}
      <button disabled={busy} className="primary">{secret?'Verify and enable':factor.enabled?'Replace authenticator':'Set up authenticator'}</button>
    </form>}
    {error&&<p role="alert">{error}</p>}
    <button disabled={busy} onClick={close}>{codes.length?'I saved my codes':'Close'}</button>
  </section></div>;
}
