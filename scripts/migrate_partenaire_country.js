// One-time migration: set 'country' field on existing partenaire documents.
// Partenaires with pays='Guinée' get country='GN', others get country='SN'.
// Run once: node scripts/migrate_partenaire_country.js
// Uses Firebase REST API — no service account key required.

const API_KEY    = 'AIzaSyDiveflswTJFt8YwkG-CgVNLuC36r5KLZM';
const PROJECT_ID = 'express-logistics-pro';

const args = process.argv.slice(2);
const emailIdx = args.indexOf('--email');
const passIdx  = args.indexOf('--password');
const ADMIN_EMAIL    = emailIdx >= 0 ? args[emailIdx + 1] : (process.env.SEED_EMAIL    ?? 'admin@expresslogistics.pro');
const ADMIN_PASSWORD = passIdx  >= 0 ? args[passIdx  + 1] : (process.env.SEED_PASSWORD ?? 'P12345');

const BASE_FS = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

// Country name → ISO code mapping
const PAYS_TO_CODE = {
  'Guinée': 'GN',
};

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

async function listPartenaires(token) {
  const url = `${BASE_FS}/partenaires?pageSize=300`;
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) throw new Error(`List failed: ${res.status} ${await res.text()}`);
  const body = await res.json();
  return body.documents || [];
}

async function patchCountry(token, docPath, countryCode) {
  const url = `https://firestore.googleapis.com/v1/${docPath}?updateMask.fieldPaths=country`;
  const res = await fetch(url, {
    method: 'PATCH',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fields: {
        country: { stringValue: countryCode },
      },
    }),
  });
  if (!res.ok) throw new Error(`Patch failed for ${docPath}: ${res.status} ${await res.text()}`);
}

(async () => {
  try {
    console.log('Signing in...');
    const token = await signIn();

    console.log('Fetching partenaires...');
    const docs = await listPartenaires(token);
    console.log(`Found ${docs.length} partenaire(s)`);

    let updated = 0;
    let skipped = 0;

    for (const doc of docs) {
      const fields = doc.fields || {};
      const name = doc.name; // full path
      const id = name.split('/').pop();
      const existingCountry = fields.country?.stringValue;
      const pays = fields.pays?.stringValue;
      const partName = fields.name?.stringValue || fields.displayName?.stringValue || id;

      if (existingCountry) {
        console.log(`  ✓ ${partName} — already has country='${existingCountry}', skipping`);
        skipped++;
        continue;
      }

      // Derive country from pays field
      const countryCode = PAYS_TO_CODE[pays] || 'SN';
      console.log(`  → ${partName} — pays='${pays || '(none)'}' → setting country='${countryCode}'`);
      await patchCountry(token, name, countryCode);
      updated++;
    }

    console.log(`\nDone! Updated: ${updated}, Skipped: ${skipped}`);
  } catch (e) {
    console.error('Error:', e.message);
    process.exit(1);
  }
})();
