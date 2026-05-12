// One-time backfill: for each `stock_livreurs` doc missing `gestionnaireId`,
// look up the most recent `mouvements_stock` doc with type='sortie' for the
// same (livreurId/produitId or partenaireId/produitId) and copy its `userId`
// (which corresponds to the gestionnaire who ravitailléd the livreur).
//
// If no movement is found, the doc is left as-is.
//
// Usage:
//   node scripts/backfill_stock_livreur_gestionnaire.js --email <admin> --password <pwd>
//   node scripts/backfill_stock_livreur_gestionnaire.js --email <admin> --password <pwd> --dry-run

const API_KEY    = 'AIzaSyDiveflswTJFt8YwkG-CgVNLuC36r5KLZM';
const PROJECT_ID = 'express-logistics-pro';

const args = process.argv.slice(2);
const emailIdx = args.indexOf('--email');
const passIdx  = args.indexOf('--password');
const DRY_RUN  = args.includes('--dry-run');
const ADMIN_EMAIL    = emailIdx >= 0 ? args[emailIdx + 1] : (process.env.SEED_EMAIL    ?? 'admin@expresslogistics.pro');
const ADMIN_PASSWORD = passIdx  >= 0 ? args[passIdx  + 1] : (process.env.SEED_PASSWORD ?? 'P12345');

const BASE_FS = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

async function signIn() {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${API_KEY}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: ADMIN_EMAIL, password: ADMIN_PASSWORD, returnSecureToken: true }),
    },
  );
  if (!res.ok) throw new Error(`Auth failed: ${res.status} ${await res.text()}`);
  return (await res.json()).idToken;
}

function s(v) { return v?.stringValue ?? ''; }
function ts(v) { return v?.timestampValue ?? null; }

async function listAll(collection, token) {
  const out = [];
  let pageToken;
  do {
    const url = new URL(`${BASE_FS}/${collection}`);
    url.searchParams.set('pageSize', '300');
    if (pageToken) url.searchParams.set('pageToken', pageToken);
    const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
    if (!res.ok) throw new Error(`List ${collection} failed: ${res.status} ${await res.text()}`);
    const data = await res.json();
    (data.documents ?? []).forEach(d => out.push(d));
    pageToken = data.nextPageToken;
  } while (pageToken);
  return out;
}

async function patchDoc(name, fieldName, value, token) {
  const url = `https://firestore.googleapis.com/v1/${name}?updateMask.fieldPaths=${fieldName}`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ fields: { [fieldName]: { stringValue: value } } }),
  });
  if (!res.ok) throw new Error(`Patch failed: ${res.status} ${await res.text()}`);
}

async function main() {
  console.log(DRY_RUN ? '🔎 DRY-RUN mode (no writes)\n' : '🚀 LIVE backfill\n');
  const token = await signIn();
  console.log('✅ Authenticated');

  const stocks = await listAll('stock_livreurs', token);
  console.log(`📦 ${stocks.length} stock_livreurs doc(s) found`);

  const missing = stocks.filter(d => !s(d.fields?.gestionnaireId));
  console.log(`🔍 ${missing.length} doc(s) sans gestionnaireId\n`);
  if (missing.length === 0) {
    console.log('🎉 Rien à faire.');
    return;
  }

  // Load all sortie movements once
  const movs = await listAll('mouvements_stock', token);
  const sorties = movs.filter(m => s(m.fields?.type) === 'sortie');
  console.log(`📜 ${sorties.length} mouvement(s) de type 'sortie' charg\u00e9(s)\n`);

  let updated = 0;
  let unmatched = 0;
  for (const stockDoc of missing) {
    const f = stockDoc.fields ?? {};
    const livreurId    = s(f.livreurId);
    const produitId    = s(f.produitId);
    const partenaireId = s(f.partenaireId);

    // Find sortie movements matching this product+partenaire, sorted by createdAt asc.
    // We can't always link by livreurId because mouvements_stock doesn't store it
    // explicitly in some flows — but we filter by produitId+partenaireId.
    const candidates = sorties
      .filter(m => s(m.fields?.produitId) === produitId && s(m.fields?.partenaireId) === partenaireId)
      .sort((a, b) => (ts(a.fields?.createdAt) ?? '').localeCompare(ts(b.fields?.createdAt) ?? ''));

    // Pick the most recent one — its userId is the gestionnaire who ravitailléd.
    const lastSortie = candidates[candidates.length - 1];
    const gestionnaireId = lastSortie ? s(lastSortie.fields?.userId) : '';

    if (!gestionnaireId) {
      console.log(`  ⚠️  ${stockDoc.name.split('/').pop()} (livreur=${livreurId.slice(0,8)}, produit=${produitId.slice(0,8)}) — aucun mouvement sortie trouvé`);
      unmatched++;
      continue;
    }

    if (DRY_RUN) {
      console.log(`  [DRY] ${stockDoc.name.split('/').pop()} → gestionnaireId=${gestionnaireId}`);
    } else {
      await patchDoc(stockDoc.name, 'gestionnaireId', gestionnaireId, token);
      console.log(`  ✅  ${stockDoc.name.split('/').pop()} → gestionnaireId=${gestionnaireId}`);
    }
    updated++;
  }

  console.log(`\n🎉 Backfill ${DRY_RUN ? 'simulated' : 'done'}`);
  console.log(`   ${updated} doc(s) mis à jour`);
  if (unmatched > 0) console.log(`   ⚠️  ${unmatched} doc(s) sans correspondance — à corriger manuellement`);
}

main().catch(err => {
  console.error('❌ Backfill failed:', err);
  process.exit(1);
});
