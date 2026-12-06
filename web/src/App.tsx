import './App.css';

// Renders the back-office landing and status page for phase zero.
export function App() {
  return (
    <main className="container">
      <header className="header">
        <span className="badge">Phase P0 — Environnement prêt</span>
        <h1>InsureFlow AI — Espace de gestion back-office</h1>
      </header>

      <section className="card" aria-label="Présentation du portail">
        <p>
          Ce portail web est réservé aux <strong>Gestionnaires</strong> et{' '}
          <strong>Administrateurs</strong> habilités pour le suivi et
          l&apos;instruction des dossiers de sinistres.
        </p>
        <p className="muted">
          Application de démonstration — données fictives uniquement, sans
          valeur contractuelle.
        </p>
      </section>
    </main>
  );
}

export default App;
