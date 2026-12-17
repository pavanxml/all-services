import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import 'leaflet/dist/leaflet.css';
import './styles.css';

export const metadata: Metadata = { title: 'ONECARE Admin', description: 'ONECARE marketplace operations' };

export default function Layout({ children }: { children: ReactNode }) {
  return <html lang="en-IN"><body>{children}</body></html>;
}
