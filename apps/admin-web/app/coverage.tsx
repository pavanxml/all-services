'use client';

import { MapPin, Radio } from 'lucide-react';
import { FormEvent, useEffect, useRef, useState } from 'react';
import type { Circle, Map as LeafletMap } from 'leaflet';
import { City, request } from './client';

type Geometry = { latitude: number; longitude: number; radiusKm: number; dispatchKm: number };

function MapEditor({ geometry, onCenter }: { geometry: Geometry; onCenter: (latitude: number, longitude: number) => void }) {
  const node = useRef<HTMLDivElement>(null);
  const refs = useRef<{map: LeafletMap; circle: Circle} | null>(null);
  const latest = useRef(geometry);
  const handler = useRef(onCenter);
  const [error, setError] = useState('');
  useEffect(() => { latest.current = geometry; handler.current = onCenter; }, [geometry, onCenter]);
  useEffect(() => {
    let disposed = false;
    import('leaflet').then((L) => {
      if (!node.current || disposed) return;
      const start = latest.current;
      const map = L.map(node.current, { scrollWheelZoom: false }).setView([start.latitude, start.longitude], 11);
      L.tileLayer(process.env.NEXT_PUBLIC_MAP_TILES_URL || 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>',
      }).on('tileerror', () => setError('Street tiles are temporarily unavailable. You can still edit the coordinates.')).addTo(map);
      const circle = L.circle([start.latitude, start.longitude], { radius: start.radiusKm * 1000, color: '#08766a', fillOpacity: 0.13 }).addTo(map);
      map.fitBounds(circle.getBounds(), { padding: [14, 14], maxZoom: 15 });
      map.on('click', ({ latlng }) => handler.current(Number(latlng.lat.toFixed(6)), Number(latlng.lng.toFixed(6))));
      refs.current = { map, circle };
    }).catch(() => setError('The map viewer could not be loaded.'));
    return () => { disposed = true; refs.current?.map.remove(); refs.current = null; };
  }, []);
  useEffect(() => {
    const current = refs.current;
    if (!current || !Number.isFinite(geometry.latitude) || !Number.isFinite(geometry.longitude) || geometry.radiusKm < 1) return;
    current.circle.setLatLng([geometry.latitude, geometry.longitude]).setRadius(geometry.radiusKm * 1000);
  }, [geometry]);
  return <><div className="coverage-map" ref={node} aria-label="City coverage map"/>{error && <p className="alert">{error}</p>}</>;
}

export function Coverage({ city, token, saved }: { city: City; token: string; saved: (city: City) => void }) {
  const [geometry, setGeometry] = useState<Geometry>({ latitude: city.center_lat, longitude: city.center_lng,
    radiusKm: city.radius_km, dispatchKm: city.dispatch_km });
  const [showMap, setShowMap] = useState(false);
  const [feedback, setFeedback] = useState('');
  const [error, setError] = useState(false);
  const [busy, setBusy] = useState(false);
  const change = (field: keyof Geometry, value: number) => setGeometry((current) => ({ ...current, [field]: value }));
  async function save(event: FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(false);
    try {
      const updated = await request<City>('/admin/coverage/' + city.id, token, 'PATCH', geometry);
      saved({ ...city, ...updated });
      setFeedback('Coverage saved for ' + city.name);
    } catch (value) { setError(true); setFeedback((value as Error).message); }
    finally { setBusy(false); }
  }
  return <div className="overview-grid">
    <article className="card">
      <div className="card-title"><div><h2>{city.name} service area</h2><p>Load the map and tap to set the centre.</p></div>
        {!showMap && <button className="secondary" onClick={() => setShowMap(true)}>Load street map</button>}</div>
      {showMap ? <MapEditor geometry={geometry} onCenter={(latitude, longitude) => setGeometry((current) => ({...current, latitude, longitude}))}/> :
        <div className="coverage-placeholder"><MapPin size={34}/><strong>{geometry.radiusKm} km service radius</strong></div>}
    </article>
    <form className="card coverage-form" onSubmit={save}>
      <h2><Radio size={18}/> Coverage settings</h2>
      <div className="coordinates"><label>Latitude<input required type="number" min={-90} max={90} step="any" value={geometry.latitude}
        onChange={(event) => change('latitude', event.target.valueAsNumber)}/></label>
        <label>Longitude<input required type="number" min={-180} max={180} step="any" value={geometry.longitude}
          onChange={(event) => change('longitude', event.target.valueAsNumber)}/></label></div>
      <label>Service radius (km)<input required type="number" min={1} max={100} step="any" value={geometry.radiusKm}
        onChange={(event) => change('radiusKm', event.target.valueAsNumber)}/></label>
      <label>Dispatch radius (km)<input required type="number" min={1} max={100} step="any" value={geometry.dispatchKm}
        onChange={(event) => change('dispatchKm', event.target.valueAsNumber)}/></label>
      <p>PIN codes served: {city.pins.join(', ')}. A recent worker location is required for proximity dispatch.</p>
      <button className="primary" disabled={busy}>{busy ? 'Saving…' : 'Save coverage'}</button>
      {feedback && <p role="status" className={error ? 'alert' : ''}>{feedback}</p>}
    </form>
  </div>;
}
