// Seed script to create the 4 delivery zones in Firestore.
// Run once: node scripts/seed_zones.js
// Uses Firebase REST API — no service account key required.

const API_KEY    = 'AIzaSyDiveflswTJFt8YwkG-CgVNLuC36r5KLZM';
const PROJECT_ID = 'express-logistics-pro';

// Credentials via args: --email xxx --password yyy  OR env vars
const args = process.argv.slice(2);
const emailIdx = args.indexOf('--email');
const passIdx  = args.indexOf('--password');
const ADMIN_EMAIL    = emailIdx >= 0 ? args[emailIdx + 1] : (process.env.SEED_EMAIL    ?? 'admin@expresslogistics.pro');
const ADMIN_PASSWORD = passIdx  >= 0 ? args[passIdx  + 1] : (process.env.SEED_PASSWORD ?? 'P12345');

const BASE_FS = `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents`;

// ── helpers ──

async function signIn() {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${API_KEY}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: ADMIN_EMAIL, password: ADMIN_PASSWORD, returnSecureToken: true }),
    }
  );
  const data = await res.json();
  if (!res.ok) throw new Error(`Auth failed: ${data.error?.message}`);
  return data.idToken;
}

function toFirestoreValue(val) {
  if (val === null || val === undefined) return { nullValue: null };
  if (typeof val === 'boolean')          return { booleanValue: val };
  if (typeof val === 'number')           return Number.isInteger(val) ? { integerValue: String(val) } : { doubleValue: val };
  if (typeof val === 'string')           return { stringValue: val };
  if (val instanceof Date)               return { timestampValue: val.toISOString() };
  if (Array.isArray(val))                return { arrayValue: { values: val.map(toFirestoreValue) } };
  if (typeof val === 'object') {
    const fields = {};
    for (const [k, v] of Object.entries(val)) fields[k] = toFirestoreValue(v);
    return { mapValue: { fields } };
  }
  return { stringValue: String(val) };
}

function toFields(obj) {
  const fields = {};
  for (const [k, v] of Object.entries(obj)) fields[k] = toFirestoreValue(v);
  return { fields };
}

async function listZones(token) {
  const res = await fetch(`${BASE_FS}/zones`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const data = await res.json();
  return data.documents ?? [];
}

async function deleteDoc(name, token) {
  await fetch(`https://firestore.googleapis.com/v1/${name}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${token}` },
  });
}

async function createZone(zone, token) {
  const res = await fetch(`${BASE_FS}/zones`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify(toFields({ ...zone, createdAt: new Date(), createdBy: 'seed_script', updatedAt: new Date() })),
  });
  if (!res.ok) {
    const err = await res.json();
    throw new Error(`Create failed: ${JSON.stringify(err)}`);
  }
}

const ZONES = [
  // ══════════════════════════════════════════════════════════════════════
  // SÉNÉGAL (FCFA)
  // ══════════════════════════════════════════════════════════════════════
  {
    name: 'Zone 1 — Dakar Centre',
    country: 'SN',
    currency: 'FCFA',
    defaultDeliveryFee: 2000,
    defaultShippingFee: 2000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Plateau & alentours
      'plateau', 'dakar plateau', 'ile de goree', 'goree',
      // Fann
      'fann', 'fann residence', 'fann hock', 'fann patte doie',
      // Mermoz / Point E
      'mermoz', 'mermoz sacre coeur', 'point e', 'pointe e', 'amitie 1', 'amitie 2', 'amitie 3',
      // Ouakam / Mamelles
      'ouakam', 'mamelles', 'cite biagui', 'mermoz pyrotechnie',
      // Médina / Fass / Colobane / Gueule Tapée
      'medina', 'fass', 'fass mbao', 'fass delorme', 'fass paillote',
      'colobane', 'gueule tapee', 'rebeuss', 'tilene',
      // Grand Dakar / Dieuppeul / Derklé / Biscuiterie
      'grand dakar', 'dieuppeul', 'derkle', 'biscuiterie', 'castors',
      'hlm', 'hlm 1', 'hlm 2', 'hlm 3', 'hlm 4', 'hlm 5', 'hlm grand yoff',
      // Hann
      'hann', 'hann maristes', 'hann bel air', 'hann plage', 'mariste',
      // SICAP / Liberté
      'sicap', 'sicap liberte', 'sicap baobab', 'sicap mermoz', 'sicap rue 10',
      'sicap amitie', 'sicap dieuppeul', 'sicap foire', 'sicap karack',
      'liberte 1', 'liberte 2', 'liberte 3', 'liberte 4', 'liberte 5', 'liberte 6','jvc',
      // Sacré-Cœur / Jet d'eau / VDN
      'sacre coeur', 'sacre coeur 1', 'sacre coeur 2', 'sacre coeur 3', 'jv',
      'jet deau', 'nord foire', 'vdn', 'cite keur gorgui', 'keur gorgui',
      // Parcelles Assainies
      'parcelles', 'parcelles assainies',
      'unite 1', 'unite 2', 'unite 3', 'unite 4', 'unite 5',
      'unite 6', 'unite 7', 'unite 8', 'unite 9', 'unite 10',
      'unite 11', 'unite 12', 'unite 13', 'unite 14', 'unite 15',
      'unite 16', 'unite 17', 'unite 18', 'unite 19', 'unite 20',
      'unite 21', 'unite 22', 'unite 23', 'unite 24', 'unite 25', 'unite 26',
      // Grand Yoff / Patte d'Oie
      'grand yoff', 'patte doie', 'patte doie builders', 'cite mixta',
      // Cambérène / Yoff
      'camberene', 'camberene 1', 'camberene 2',
      // Gibraltar / Zone A‑B
      'gibraltar', 'zone a', 'zone b',
    ],
  },
  {
    name: 'Zone 2 — Guédiawaye / Pikine / Almadies',
    country: 'SN',
    currency: 'FCFA',
    defaultDeliveryFee: 2500,
    defaultShippingFee: 2500,
    isActive: true,
    polygon: [],
    quartiers: [
      // Guédiawaye
      'guediawaye', 'gue diawaye', 'golf sud', 'golf nord',
      'wakhinane', 'wakhinane nimzatt', 'nimzatt', 'ndiarrame', 'sam notaire',
      'daroukhane', 'medina gounass', 'ben baraque', 'cite shs',
      'darou salam', 'hamo', 'hamo 1', 'hamo 2', 'hamo 3', 'hamo 4', 'hamo 5', 'hamo 6',
      'bene tally', 'bountou pikine', 'angle mousse',
      // Pikine
      'pikine', 'pikine icotaf', 'pikine rue 10', 'pikine est',
      'pikine nord', 'pikine tally boumack', 'pikine tally boubess',
      'pikine tally bou mack', 'tally icotaf', 'tally boumack',
      'technopole', 'dalifort', 'dalifort foirail',
      'guinaw rails nord', 'guinaw rails sud', 'guinaw rail',
      'diamaguene', 'diamaguene sicap mbao',
      'mbao rail', 'zone de recasement',
      // Almadies / Ngor / Yoff
      'ngor', 'almadies', 'pointe des almadies',
      'yoff', 'yoff layene', 'yoff tonghor', 'yoff djily mbaye', 'yoff ocean',
      'virage', 'cite biagui',
    ],
  },
  {
    name: 'Zone 3 — Thiaroye / Keur Massar',
    country: 'SN',
    currency: 'FCFA',
    defaultDeliveryFee: 3000,
    defaultShippingFee: 3000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Thiaroye
      'thiaroye', 'thiaroye gare', 'thiaroye sur mer', 'thiaroye kao',
      'thiaroye azur', 'thiaroye djiddah',
      // Diamaguène / Sicap Mbao
      'gadaye', 'cite gadaye', 'keur mbaye fall',
      'tivaouane peulh', 'niacoulrab', 'niaga',
      'yeumbeul sud', 'yeumbeul nord',
      // Keur Massar
      'keur massar', 'keur massar nord', 'keur massar sud',
      'malika', 'jaxaay', 'cite jaxaay',
      'boune', 'lansar', 'arafat',
      // Mbao
      'mbao', 'petit mbao', 'grand mbao', 'mbao commune', 'mbao baobab',
    ],
  },
  {
    name: 'Zone 4 — Rufisque / Régions',
    country: 'SN',
    currency: 'FCFA',
    defaultDeliveryFee: 4000,
    defaultShippingFee: 4000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Rufisque
      'rufisque', 'rufisque est', 'rufisque ouest', 'rufisque nord',
      'bargny', 'minam', 'sendou', 'diender',
      // Bambilor / Sangalkam / Diamniadio
      'bambilor', 'sangalkam', 'diamniadio', 'sebikotane',
      'lac rose', 'niaga', 'ndiakhirate',
      'guereo', 'popenguine', 'ndayane',
      // Grandes villes régionales
      'thies', 'thies nord', 'thies sud', 'pout',
      'mbour', 'saly', 'saly portudal', 'somone', 'ngaparou', 'joal', 'joal fadiouth',
      'saint louis', 'saint louis nord', 'saint louis sud', 'richard toll', 'dagana', 'ross bethio',
      'kaolack', 'kaolack nord', 'nioro du rip', 'kaffrine',
      'ziguinchor', 'cap skirring', 'oussouye', 'bignona', 'kolda',
      'tambacounda', 'kedougou', 'matam', 'louga', 'diourbel', 'touba', 'mbacke',
      'fatick', 'foundiougne', 'sedhiou',
    ],
  },

  // ══════════════════════════════════════════════════════════════════════
  // GUINÉE CONAKRY (GNF)
  // ══════════════════════════════════════════════════════════════════════
  {
    name: 'Zone 1 — Kaloum',
    country: 'GN',
    currency: 'GNF',
    defaultDeliveryFee: 25000,
    defaultShippingFee: 25000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Commune de Kaloum
      'kaloum', 'kaloum centre', 'boulbinet', 'boulbinet 1', 'boulbinet 2',
      'sandervalia', 'sandervalia centre', 'sandervalia port',
      'coronthie', 'coronthie centre', 'coronthie port',
      'tombo', 'tombo 1', 'tombo 2',
      'manquepas', 'manquepas 1', 'manquepas 2',
      'koulewondy', 'koulewondy 1', 'koulewondy 2',
      'almamya', 'almamya centre', 'almamya marche',
      'topaz', 'teminetaye', 'temenetaye',
      'port autonome', 'port de conakry',
      'centre ville conakry', 'centre ville',
      'sans fil', 'sans fil centre',
      'fotoba', 'conakry niger',
      'kokowonya', 'kokowuya',
      // Sous-quartiers complémentaires
      'boulbinet port', 'cite ministerielle', 'camayenne basse',
    ],
  },
  {
    name: 'Zone 2 — Dixinn / Ratoma',
    country: 'GN',
    currency: 'GNF',
    defaultDeliveryFee: 30000,
    defaultShippingFee: 30000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Commune de Dixinn
      'dixinn', 'dixinn centre', 'dixinn port', 'dixinn gare',
      'belle vue', 'belle vue centre', 'belle vue dixinn',
      'cameroun', 'cameroun dixinn',
      'landreah', 'landreah centre', 'landreah rail',
      'kenien', 'donka', 'donka hopital',
      'universite gamal', 'universite', 'cite chemin de fer',
      'hafia', 'hafia miniere', 'hafia 1', 'hafia 2',
      'dixinn port 1', 'dixinn port 2',
      // Commune de Ratoma
      'ratoma', 'ratoma centre', 'ratoma marche',
      'nongo', 'nongo taady', 'nongo village',
      'kipe', 'kipé', 'kipe dadia', 'kipe 2', 'kipe village',
      'kaporo', 'kaporo centre', 'kaporo rails', 'kaporo rail',
      'taouyah', 'taouyah centre', 'taouyah marche', 'taouyah cite',
      'lambandji', 'lambandji centre', 'lambandji rail',
      'cosa', 'cosa centre', 'cosa marche',
      'hamdallaye', 'hamdallaye 1', 'hamdallaye 2', 'hamdallaye marche',
      'bambeto', 'bambeto centre', 'bambeto marche',
      'koloma', 'koloma soloprimo', 'koloma centre', 'koloma marche',
      'sonfonia', 'sonfonia centre', 'sonfonia gare', 'sonfonia t7', 'sonfonia t8',
      'simbaya', 'simbaya gare', 'simbaya 1', 'simbaya 2',
      'dar es salam', 'dar es salam 1', 'dar es salam 2',
      'cobaya', 'cobaya centre',
      'wanindara', 'wanindara rail',
      'demoudoula', 'mariador',
    ],
  },
  {
    name: 'Zone 3 — Matam / Matoto',
    country: 'GN',
    currency: 'GNF',
    defaultDeliveryFee: 40000,
    defaultShippingFee: 40000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Commune de Matam
      'matam', 'matam centre', 'matam marche', 'matam port',
      'madina', 'madina centre', 'madina marche', 'madina port',
      'boussoura', 'boussoura centre',
      'sandervalia matam',
      'port matam', 'port de matam',
      'bonfi', 'bonfi centre', 'bonfi marche',
      'laginya', 'laginya centre',
      'hermakono', 'hermakono centre',
      'coleah', 'coleyah', 'coleah centre',
      'cameroun matam',
      // Commune de Matoto
      'matoto', 'matoto centre', 'matoto marche',
      'sangoyah', 'sangoyah centre', 'sangoyah marche',
      'kissosso', 'kissosso centre', 'kissosso plateau',
      'enta', 'enta marche', 'enta centre',
      'dabompa', 'dabompa centre',
      'tanene', 'tanene centre',
      'gbessia', 'gbessia centre', 'gbessia port', 'gbessia 1', 'gbessia 2',
      'cite de lair', "cite de l'air",
      'km36', 'km 36',
      'dabondy', 'dabondy 1', 'dabondy 2', 'dabondy 3',
      'tombolia', 'tombolia centre',
      'yimbaya', 'yimbaya centre', 'yimbaya gare',
      'lansanaya', 'lansanaya centre', 'lansanaya marche',
      'koza', 'koza centre',
      'sonfonia t5', 'sonfonia t6',
      'dar es salam matoto',
    ],
  },
  {
    name: 'Zone 4 — Grand Conakry / Régions',
    country: 'GN',
    currency: 'GNF',
    defaultDeliveryFee: 45000,
    defaultShippingFee: 45000,
    isActive: true,
    polygon: [],
    quartiers: [
      // Périphérie Conakry
      'kagbelen', 'kagbelen centre', 'sangoyah km',
      'sonfonia km', 'sonfonia km36',
      // Préfectures proches
      'coyah', 'coyah centre', 'coyah marche',
      'dubreka', 'dubreka centre', 'dubreka marche',
      'manéah', 'maneah', 'maneah centre',
      'forécariah', 'forecariah', 'forecariah centre',
      'tanene prefecture',
      // Moyenne Guinée
      'kindia', 'kindia centre', 'kindia marche',
      'mamou', 'mamou centre',
      'dalaba', 'dalaba centre',
      'pita', 'pita centre',
      'labe', 'labé', 'labe centre',
      'koubia', 'tougue', 'lelouma', 'mali',
      // Haute Guinée
      'kankan', 'kankan centre',
      'siguiri', 'siguiri centre',
      'kouroussa', 'kouroussa centre',
      'faranah', 'faranah centre',
      'dabola', 'dinguiraye',
      // Guinée forestière
      'nzerekore', 'nzérékoré', 'nzerekore centre',
      'macenta', 'macenta centre',
      'kissidougou', 'kissidougou centre',
      'gueckedou', 'guéckédou', 'gueckedou centre',
      'beyla', 'lola', 'yomou',
      // Basse Guinée
      'boke', 'boké', 'boke centre',
      'kamsar', 'fria', 'boffa',
      'telimele', 'gaoual', 'koundara',
    ],
  },
];

async function seedZones() {
  console.log('🔐 Signing in as admin...');
  const token = await signIn();
  console.log('✅ Authenticated.\n');

  const existing = await listZones(token);
  if (existing.length > 0) {
    console.log(`⚠️  ${existing.length} zone(s) already exist in Firestore.`);
    if (!process.argv.includes('--force')) {
      console.log('Run with --force to overwrite: node scripts/seed_zones.js --force');
      process.exit(0);
    }
    console.log('--force detected. Deleting existing zones...');
    for (const doc of existing) await deleteDoc(doc.name, token);
    console.log('Existing zones deleted.\n');
  }

  for (const zone of ZONES) {
    await createZone(zone, token);
    console.log(`✅ Created: ${zone.name} [${zone.country}] (${zone.quartiers.length} quartiers, ${zone.defaultDeliveryFee} ${zone.currency})`);
  }

  const counts = {};
  ZONES.forEach(z => { counts[z.country] = (counts[z.country] || 0) + 1; });
  console.log(`\n🎉 ${ZONES.length} zones created successfully in Firestore!`);
  console.log(`   🇸🇳 Sénégal:        ${counts['SN'] || 0} zones (FCFA)`);
  console.log(`   🇬🇳 Guinée Conakry: ${counts['GN'] || 0} zones (GNF)`);

  ZONES.forEach(z => {
    console.log(`  • ${z.name}: ${z.defaultDeliveryFee} ${z.currency} livraison / ${z.defaultShippingFee} ${z.currency} expédition — ${z.quartiers.length} quartiers`);
  });
}

seedZones().catch(err => {
  console.error('Error seeding zones:', err);
  process.exit(1);
});
