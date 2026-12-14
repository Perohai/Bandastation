import { storage } from 'common/storage';
import { type ReactNode, useEffect, useState } from 'react';
import { Icon } from 'tgui-core/components';
import { NtosWindow, Window } from '../layouts';

import '../styles/interfaces/Freight.scss';

const themeKey = 'overmap-freight-theme';

export function FreightContent({
  children,
  ntos,
  title,
  context,
  page,
}: {
  children: ReactNode;
  ntos?: boolean;
  title: string;
  context?: string | null;
  page?: string | number;
}) {
  const [mode, setMode] = useState<'light' | 'dark' | null>(null);
  useEffect(() => {
    let mounted = true;
    storage.get(themeKey).then((value) => {
      if (mounted && (value === 'light' || value === 'dark')) {
        setMode((current) => current ?? value);
      }
    });
    return () => {
      mounted = false;
    };
  }, []);
  const dark = mode !== 'light';
  const Content = ntos ? NtosWindow.Content : Window.Content;
  const toggleLabel = dark ? 'Светлая тема' : 'Тёмная тема';
  return (
    <Content
      key={page}
      fitted
      scrollable
      className={dark ? 'Freight Freight--dark' : 'Freight'}
    >
      <header className="FreightBrand">
        <svg aria-hidden="true" width="32" height="32" viewBox="0 0 32 32">
          <rect width="32" height="32" rx="9" fill="#365be6" />
          <path fill="#fff" d="M4 9h7l5 10 5-10h7l-9 15h-6z" />
          <path fill="#9ff0df" d="M13 9h6l-3 6z" />
        </svg>
        <strong>Вектор</strong>
        <span className="FreightBrand__title">{title}</span>
        <span className="FreightBrand__context">{context}</span>
        <button
          type="button"
          aria-label={toggleLabel}
          title={toggleLabel}
          onClick={() => {
            const next = dark ? 'light' : 'dark';
            setMode(next);
            storage.set(themeKey, next);
          }}
        >
          <Icon name={dark ? 'sun' : 'moon'} />
        </button>
      </header>
      {children}
    </Content>
  );
}

export function FreightRoute({
  source,
  destination,
}: {
  source: string;
  destination: string;
}) {
  return (
    <div className="FreightRoute">
      <div>
        <span>Откуда</span>
        {source}
      </div>
      <svg aria-hidden="true" viewBox="0 0 70 20" width="70" height="20">
        <circle
          cx="5"
          cy="10"
          r="3.5"
          fill="none"
          stroke="currentColor"
          strokeWidth="2"
        />
        <path
          d="M11 10H59"
          fill="none"
          stroke="currentColor"
          strokeDasharray="3 3"
          strokeWidth="1.5"
        />
        <path d="M27 3L43 10 27 17 30 10Z" fill="currentColor" />
        <path
          fill="currentColor"
          fillRule="evenodd"
          d="M64 18q-6-7-6-11a6 6 0 1 1 12 0q0 4-6 11M64 4a2.8 2.8 0 1 0 .01 0"
        />
      </svg>
      <div>
        <span>Куда</span>
        {destination}
      </div>
    </div>
  );
}

export function FreightIcon({ kind }: { kind: string }) {
  if (kind === 'passenger') {
    return (
      <div className="FreightIcon FreightIcon--passenger">
        <Icon name="user" />
      </div>
    );
  }
  return (
    <div className="FreightIcon">
      <svg aria-hidden="true" viewBox="0 0 32 32" width="32" height="32">
        {kind === 'heavy' ? (
          <>
            <path fill="#7796c4" d="M1 9L23 6L31 10 10 14Z" />
            <path fill="#334c7a" d="M1 9L10 14V27L1 22Z" />
            <path fill="#5274a6" d="M10 14L31 10V23L10 27Z" />
            <path
              stroke="#b9d3f8"
              strokeWidth="1.4"
              d="M13 16v8m4-9v8m4-9v8m4-9v8m3-9v8"
            />
          </>
        ) : (
          <>
            <path fill="#ffd294" d="M2 9L16 2 30 9 16 16Z" />
            <path fill="#e9a447" d="M2 9L16 16V31L2 23Z" />
            <path fill="#b96b31" d="M16 16L30 9V23L16 31Z" />
            <path fill="#fff1ce" d="M8 6L12 4 26 11V17L22 19V13Z" />
            <path fill="#fff7e9" d="M5 16L11 19V23L5 20Z" />
          </>
        )}
      </svg>
    </div>
  );
}
