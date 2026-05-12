// One-time migration: align `produits.stockDisponible` with the new stock model.
//
// New model:
//   - `allocation.quantiteAllouee` = stock physically handed to the gestionnaire.
//   - `produits.stockDisponible`   = warehouse stock NOT yet allocated.
//   - Invariant: warehouseTotal = stockDisponible + SUM(allouee)
//                                       + SUM(livreur.quantite)  [already counted via sortie]
//
// Under the OLD model, `allocateStock` did not debit the warehouse. Only
// ravitaillement debited it. So stock still physically at the gestionnaire
// (`allouee - sortie`) is counted twice today:
//   - once in `produits.stockDisponible`
//   - once in `allocation.quantiteAllouee`
//
// This script fixes that by running, for every allocation document:
//   produits[produitId].stockDisponible -= (allouee - sortie)
//
// ⚠ Run ONCE, after deploying the new code. Always back up Firestore first.
//
// Usage:
//   node scripts/migrate_stock_model.js --email <admin> --password <pwd>
//   node scripts/migrate_stock_model.js --email <admin> --password <pwd> --dry-run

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

function parseInt_(v) {
  if (v == null) return 0;
  if (v.integerValue != null) return Number(v.integerValue);
  if (v.doubleValue  != null) return Math.round(v.doubleValue);
  return 0;
}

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

const PRODUITS_COLLECTION = 'produits_catalogue';

async function getProduit(produitId, token) {
  const res = await fetch(`${BASE_FS}/${PRODUITS_COLLECTION}/${produitId}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) return null;
  return res.json();
}

async function patchProduitStock(produitId, newStock, token) {
  const url = `${BASE_FS}/${PRODUITS_COLLECTION}/${produitId}?updateMask.fieldPaths=stockDisponible`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ fields: { stockDisponible: { integerValue: String(newStock) } } }),
  });
  if (!res.ok) throw new Error(`Patch produit ${produitId} failed: ${res.status} ${await res.text()}`);
}

async function main() {
  console.log(DRY_RUN ? '🔎 DRY-RUN mode (no writes)\n' : '🚀 LIVE migration\n');
  const token = await signIn();
  console.log('✅ Authenticated');

  // 1. Group pending quantities by produitId: pending = allouee - sortie per allocation
  const allocs = await listAll('stock_gestionnaires', token);
  console.log(`📦 ${allocs.length} allocation(s) found`);

  const pendingByProduit = new Map();
  for (const doc of allocs) {
    const fields = doc.fields ?? {};
    const produitId = fields.produitId?.stringValue;
    if (!produitId) continue;
    const allouee = parseInt_(fields.quantiteAllouee);
    const sortie  = parseInt_(fields.quantiteSortie);
    const pending = Math.max(0, allouee - sortie);
    if (pending > 0) {
      pendingByProduit.set(produitId, (pendingByProduit.get(produitId) ?? 0) + pending);
    }
  }

  console.log(`🧮 ${pendingByProduit.size} produit(s) with pending stock at gestionnaires\n`);

  // 2. For each produit, decrement stockDisponible by its pending sum
  let updated = 0;
  let skipped = 0;
  let wouldGoNegative = 0;
  for (const [produitId, pending] of pendingByProduit) {
    const produit = await getProduit(produitId, token);
    if (!produit) {
      console.log(`  ⚠️  produit ${produitId} introuvable — skipped`);
      skipped++;
      continue;
    }
    const nom = produit.fields?.nom?.stringValue ?? produitId;
    const current = parseInt_(produit.fields?.stockDisponible);
    const next = current - pending;

    if (next < 0) {
      console.log(`  ⚠️  ${nom} : stockDisponible ${current} − pending ${pending} = ${next} (NÉGATIF — clampé à 0)`);
      wouldGoNegative++;
    }
    const safeNext = Math.max(0, next);

    if (DRY_RUN) {
      console.log(`  [DRY] ${nom} : ${current} → ${safeNext} (−${pending})`);
    } else {
      await patchProduitStock(produitId, safeNext, token);
      console.log(`  ✅  ${nom} : ${current} → ${safeNext} (−${pending})`);
    }
    updated++;
  }

  console.log(`\n🎉 Migration ${DRY_RUN ? 'simulated' : 'done'}`);
  console.log(`   ${updated} produit(s) mis à jour`);
  if (wouldGoNegative > 0) console.log(`   ⚠️  ${wouldGoNegative} produit(s) auraient été négatifs (clampés à 0) — vérifier les stocks physiques.`);
  if (skipped > 0)          console.log(`   ${skipped} produit(s) introuvables — ignorés`);
}

main().catch(err => {
  console.error('❌ Migration failed:', err);
  process.exit(1);
});
