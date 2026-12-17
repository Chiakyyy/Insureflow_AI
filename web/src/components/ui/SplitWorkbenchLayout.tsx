import React from 'react';

// Renders a responsive two-column workbench with a sticky action sidebar.
export function SplitWorkbenchLayout({
  primary,
  sidebar,
}: {
  primary: React.ReactNode;
  sidebar: React.ReactNode;
}) {
  return (
    <div className="split-workbench">
      <div>{primary}</div>
      <aside className="split-workbench-sidebar">{sidebar}</aside>
    </div>
  );
}
