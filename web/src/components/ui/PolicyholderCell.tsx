// Displays a policyholder monogram avatar, name, and muted email.
export function PolicyholderCell({
  displayName,
  email,
}: {
  displayName: string | null;
  email: string | null;
}) {
  const primary = displayName || email || '—';
  const initials = primary
    .split(/\s+/)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? '')
    .join('');

  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
      <div
        style={{
          width: 32,
          height: 32,
          borderRadius: 999,
          background: 'var(--color-surface-muted)',
          border: '1px solid var(--color-border)',
          display: 'grid',
          placeItems: 'center',
          fontSize: 12,
          fontWeight: 700,
          color: 'var(--color-primary)',
          flexShrink: 0,
        }}
      >
        {initials || '?'}
      </div>
      <div>
        <div style={{ fontWeight: 600 }}>{primary}</div>
        <div style={{ fontSize: 12, color: 'var(--color-text-muted)' }}>
          {displayName ? (email ?? '') : 'Nom non renseigné'}
        </div>
      </div>
    </div>
  );
}
