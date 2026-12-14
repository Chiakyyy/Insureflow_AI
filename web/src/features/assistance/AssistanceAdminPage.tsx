import React, { useEffect, useState } from 'react';
import { z } from 'zod';
import { supabase } from '../../lib/supabase';

interface PartnerRow {
  id: string;
  name: string;
  partner_type: 'garage' | 'agence' | 'depannage';
  city: string;
  address: string;
  latitude: number;
  longitude: number;
  is_active: boolean;
}

const partnerSchema = z.object({
  name: z.string().min(2),
  partner_type: z.enum(['garage', 'agence', 'depannage']),
  city: z.string().min(2),
  address: z.string().min(3),
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
});

// Provides administrator crud over the assistance partners directory.
export function AssistanceAdminPage() {
  const [partners, setPartners] = useState<PartnerRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const [name, setName] = useState('');
  const [partnerType, setPartnerType] = useState<'garage' | 'agence' | 'depannage'>('garage');
  const [city, setCity] = useState('Casablanca');
  const [address, setAddress] = useState('');
  const [latitude, setLatitude] = useState('33.5731');
  const [longitude, setLongitude] = useState('-7.5898');

  const loadPartners = async () => {
    if (!supabase) return;
    setLoading(true);
    setError(null);
    try {
      const { data, error: queryError } = await supabase
        .from('assistance_partners')
        .select('*')
        .order('name', { ascending: true });
      if (queryError) throw queryError;
      setPartners((data as PartnerRow[]) ?? []);
    } catch (_) {
      setError('Impossible de charger le référentiel assistance.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadPartners();
  }, []);

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase) return;
    setError(null);

    const parsed = partnerSchema.safeParse({
      name: name.trim(),
      partner_type: partnerType,
      city: city.trim(),
      address: address.trim(),
      latitude: Number(latitude),
      longitude: Number(longitude),
    });

    if (!parsed.success) {
      setError('Veuillez vérifier les champs et les coordonnées GPS.');
      return;
    }

    setSaving(true);
    try {
      const { error: insertError } = await supabase
        .from('assistance_partners')
        .insert({
          ...parsed.data,
          is_demo: true,
          is_active: true,
          is_phone_verified: false,
        });
      if (insertError) throw insertError;
      setName('');
      setAddress('');
      await loadPartners();
    } catch (_) {
      setError('Impossible d’ajouter ce partenaire.');
    } finally {
      setSaving(false);
    }
  };

  const toggleActive = async (partner: PartnerRow) => {
    if (!supabase) return;
    if (
      !window.confirm(
        `${partner.is_active ? 'Désactiver' : 'Activer'} ${partner.name} ?`,
      )
    ) {
      return;
    }
    await supabase
      .from('assistance_partners')
      .update({ is_active: !partner.is_active })
      .eq('id', partner.id);
    await loadPartners();
  };

  return (
    <div>
      <h1>Référentiel assistance (Admin)</h1>
      <div className="card">
        <h2 style={{ marginTop: 0, fontSize: 18 }}>Ajouter un partenaire (Démo)</h2>
        {error && <p className="badge badge-danger">{error}</p>}
        <form
          onSubmit={handleCreate}
          style={{
            display: 'grid',
            gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))',
            gap: 10,
          }}
        >
          <input
            className="input"
            placeholder="Nom du service"
            value={name}
            onChange={(e) => setName(e.target.value)}
            required
          />
          <select
            className="select"
            value={partnerType}
            onChange={(e) =>
              setPartnerType(e.target.value as 'garage' | 'agence' | 'depannage')
            }
          >
            <option value="garage">Garage</option>
            <option value="agence">Agence</option>
            <option value="depannage">Dépannage</option>
          </select>
          <input
            className="input"
            placeholder="Ville"
            value={city}
            onChange={(e) => setCity(e.target.value)}
            required
          />
          <input
            className="input"
            placeholder="Adresse"
            value={address}
            onChange={(e) => setAddress(e.target.value)}
            required
          />
          <input
            className="input"
            placeholder="Latitude"
            value={latitude}
            onChange={(e) => setLatitude(e.target.value)}
            required
          />
          <input
            className="input"
            placeholder="Longitude"
            value={longitude}
            onChange={(e) => setLongitude(e.target.value)}
            required
          />
          <button className="btn btn-primary" type="submit" disabled={saving}>
            {saving ? 'Enregistrement...' : 'Ajouter'}
          </button>
        </form>
      </div>

      <div className="card">
        {loading ? (
          <p>Chargement...</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Nom</th>
                <th>Type</th>
                <th>Ville</th>
                <th>Statut</th>
                <th>Action</th>
              </tr>
            </thead>
            <tbody>
              {partners.map((p) => (
                <tr key={p.id}>
                  <td>{p.name}</td>
                  <td>{p.partner_type}</td>
                  <td>{p.city}</td>
                  <td>
                    <span
                      className={`badge ${p.is_active ? 'badge-success' : 'badge-warn'}`}
                    >
                      {p.is_active ? 'Actif' : 'Inactif'}
                    </span>
                  </td>
                  <td>
                    <button className="btn" onClick={() => toggleActive(p)}>
                      {p.is_active ? 'Désactiver' : 'Activer'}
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
