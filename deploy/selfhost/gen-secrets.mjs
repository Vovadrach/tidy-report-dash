#!/usr/bin/env node
// Prints a complete .env for the self-hosted stack to stdout.
// Usage: node gen-secrets.mjs > selfhost.env   (never commit the output)
import { createHmac, randomBytes } from 'node:crypto';

const b64url = (buf) => Buffer.from(buf).toString('base64url');
const sign = (payload, secret) => {
  const head = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify(payload));
  const sig = createHmac('sha256', secret).update(`${head}.${body}`).digest('base64url');
  return `${head}.${body}.${sig}`;
};

const jwtSecret = randomBytes(48).toString('base64url');
const iat = Math.floor(Date.now() / 1000);
const exp = iat + 10 * 365 * 24 * 3600; // 10 years, like Supabase's own keys
const key = (role) => sign({ role, iss: 'supabase', iat, exp }, jwtSecret);

process.stdout.write(`SITE_HOST=krutar.xyz
API_HOST=api.krutar.xyz

POSTGRES_PASSWORD=${randomBytes(24).toString('hex')}
JWT_SECRET=${jwtSecret}
JWT_EXPIRY=3600
ANON_KEY=${key('anon')}
SERVICE_ROLE_KEY=${key('service_role')}

DISABLE_SIGNUP=false
ENABLE_EMAIL_AUTOCONFIRM=true
SMTP_HOST=
SMTP_PORT=587
SMTP_USER=
SMTP_PASS=
SMTP_ADMIN_EMAIL=
SMTP_SENDER_NAME=Lidiya
`);
