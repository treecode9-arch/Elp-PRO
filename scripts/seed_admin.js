// Seed script to create the first admin user.
// Run once: node scripts/seed_admin.js
//
// Prerequisites:
//   npm install firebase-admin
//   Set GOOGLE_APPLICATION_CREDENTIALS to your service account key path,
//   OR download it and place it as scripts/serviceAccountKey.json

const admin = require('firebase-admin');

// Initialize with Application Default Credentials
admin.initializeApp({
  projectId: 'express-logistics-pro',
});

const auth = admin.auth();
const db = admin.firestore();

const ADMIN_EMAIL = 'admin@expresslogistics.pro';
const ADMIN_PASSWORD = 'Admin@2026!'; // Change after first login
const ADMIN_NAME = 'Super Admin';
const ADMIN_PHONE = '+22900000000';

async function seedAdmin() {
  try {
    // 1. Create Firebase Auth user
    let userRecord;
    try {
      userRecord = await auth.getUserByEmail(ADMIN_EMAIL);
      console.log('Auth user already exists:', userRecord.uid);
    } catch {
      userRecord = await auth.createUser({
        email: ADMIN_EMAIL,
        password: ADMIN_PASSWORD,
        displayName: ADMIN_NAME,
        emailVerified: true,
      });
      console.log('Created Auth user:', userRecord.uid);
    }

    // 2. Create Firestore admin document in 'admins' collection
    const userDoc = {
      email: ADMIN_EMAIL,
      name: ADMIN_NAME,
      phone: ADMIN_PHONE,
      role: 'admin',
      isActive: true,
      isAvailable: true,
      isLocked: false,
      failedLoginAttempts: 0,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    await db.collection('admins').doc(userRecord.uid).set(userDoc, { merge: true });
    console.log('Created/updated Firestore user document');

    console.log('\n=== Admin Account Created ===');
    console.log('Email:', ADMIN_EMAIL);
    console.log('Password:', ADMIN_PASSWORD);
    console.log('UID:', userRecord.uid);
    console.log('\n⚠️  Change the password after first login!');

    process.exit(0);
  } catch (error) {
    console.error('Error seeding admin:', error);
    process.exit(1);
  }
}

seedAdmin();
