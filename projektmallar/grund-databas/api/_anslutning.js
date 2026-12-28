// Skriven av Zeus. Avgör vilken databas som används och hur certifikatet kontrolleras.
// Kontrollen av certifikatet stängs aldrig av.

// Supabases publika rotcertifikat (Supabase Root 2021 CA, giltigt till 2031-04-26). Det är ingen hemlighet.
export const SUPABASE_CA = `-----BEGIN CERTIFICATE-----
MIIDxDCCAqygAwIBAgIUbLxMod62P2ktCiAkxnKJwtE9VPYwDQYJKoZIhvcNAQEL
BQAwazELMAkGA1UEBhMCVVMxEDAOBgNVBAgMB0RlbHdhcmUxEzARBgNVBAcMCk5l
dyBDYXN0bGUxFTATBgNVBAoMDFN1cGFiYXNlIEluYzEeMBwGA1UEAwwVU3VwYWJh
c2UgUm9vdCAyMDIxIENBMB4XDTIxMDQyODEwNTY1M1oXDTMxMDQyNjEwNTY1M1ow
azELMAkGA1UEBhMCVVMxEDAOBgNVBAgMB0RlbHdhcmUxEzARBgNVBAcMCk5ldyBD
YXN0bGUxFTATBgNVBAoMDFN1cGFiYXNlIEluYzEeMBwGA1UEAwwVU3VwYWJhc2Ug
Um9vdCAyMDIxIENBMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAqQXW
QyHOB+qR2GJobCq/CBmQ40G0oDmCC3mzVnn8sv4XNeWtE5XcEL0uVih7Jo4Dkx1Q
DmGHBH1zDfgs2qXiLb6xpw/CKQPypZW1JssOTMIfQppNQ87K75Ya0p25Y3ePS2t2
GtvHxNjUV6kjOZjEn2yWEcBdpOVCUYBVFBNMB4YBHkNRDa/+S4uywAoaTWnCJLUi
cvTlHmMw6xSQQn1UfRQHk50DMCEJ7Cy1RxrZJrkXXRP3LqQL2ijJ6F4yMfh+Gyb4
O4XajoVj/+R4GwywKYrrS8PrSNtwxr5StlQO8zIQUSMiq26wM8mgELFlS/32Uclt
NaQ1xBRizkzpZct9DwIDAQABo2AwXjALBgNVHQ8EBAMCAQYwHQYDVR0OBBYEFKjX
uXY32CztkhImng4yJNUtaUYsMB8GA1UdIwQYMBaAFKjXuXY32CztkhImng4yJNUt
aUYsMA8GA1UdEwEB/wQFMAMBAf8wDQYJKoZIhvcNAQELBQADggEBAB8spzNn+4VU
tVxbdMaX+39Z50sc7uATmus16jmmHjhIHz+l/9GlJ5KqAMOx26mPZgfzG7oneL2b
VW+WgYUkTT3XEPFWnTp2RJwQao8/tYPXWEJDc0WVQHrpmnWOFKU/d3MqBgBm5y+6
jB81TU/RG2rVerPDWP+1MMcNNy0491CTL5XQZ7JfDJJ9CCmXSdtTl4uUQnSuv/Qx
Cea13BX2ZgJc7Au30vihLhub52De4P/4gonKsNHYdbWjg7OWKwNv/zitGDVDB9Y2
CMTyZKG3XEu5Ghl1LEnI3QmEKsqaCLv12BnVjbkSeZsMnevJPs1Ye6TjjJwdik5P
o/bKiIz+Fq8=
-----END CERTIFICATE-----`;

export class DatabasSaknas extends Error {
  constructor(namn) {
    super(`Databasen är inte kopplad: ${namn} saknas`);
    this.status = 503;
  }
}

// Exakt jämförelse. En värd eller en användare som bara innehåller projektets ref räknas inte.
export function rattProjekt(url, ref) {
  if (url.hostname === `db.${ref}.supabase.co`) return true;
  const anvandare = decodeURIComponent(url.username);
  return url.hostname.endsWith('.pooler.supabase.com') && anvandare.slice(anvandare.indexOf('.') + 1) === ref
    && anvandare.includes('.');
}

// Inställningarna till pg. namn är miljövariablerna i ordning; den första som finns används.
export function anslutning(env = process.env, namn = ['POSTGRES_URL', 'POSTGRES_URL_NON_POOLING']) {
  const adress = namn.map((n) => env[n]).find(Boolean);
  if (!adress) throw new DatabasSaknas(namn[0]);
  let url;
  try { url = new URL(adress); } catch { throw new Error('Databasens adress har fel form'); }
  if (env.SUPABASE_PROJECT_REF && !rattProjekt(url, env.SUPABASE_PROJECT_REF)) {
    throw new Error('Databasens adress hör till ett annat projekt än SUPABASE_PROJECT_REF');
  }
  // sslmode i adressen går före ssl nedan i pg, därför tas frågedelen bort.
  url.search = '';
  const supabase = /\.supabase\.(co|com)$/.test(url.hostname);
  const lokal = ['localhost', '127.0.0.1'].includes(url.hostname);
  return {
    connectionString: url.toString(),
    ssl: lokal ? false : { rejectUnauthorized: true, ...(supabase ? { ca: SUPABASE_CA } : {}) },
    connectionTimeoutMillis: 5000,
  };
}
