// Only the isolated readback workflow can use this machine identity. No owner impersonation.
import { createRemoteJWKSet, jwtVerify, type JWTVerifyGetKey } from 'npm:jose@6.2.15';
export const ISSUER = 'https://token.actions.githubusercontent.com';
export const AUDIENCE = 'zeus-readback:zxxxmxrhvhxpvgqebqhb';
// GitHub's documented default formats identify the same repository. Both
// still require the separate signed owner/repository IDs and every gate below.
const SUBJECTS = new Set([
  'repo:Carneteg/Project-Zeus:environment:zeus-readback',
  'repo:Carneteg@83163288/Project-Zeus@1342799409:environment:zeus-readback',
]);
const keys = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`), { timeoutDuration: 5000 });
export async function verifyMachine(token: string, key: JWTVerifyGetKey = keys, now = new Date()) {
  const {payload:p} = await jwtVerify(token, key, { issuer: ISSUER, audience: AUDIENCE,
    algorithms:['RS256'], currentDate:now, maxTokenAge:'5m', clockTolerance:5, requiredClaims:['exp','iat','sub','jti'] });
  if (p.repository !== 'Carneteg/Project-Zeus' || p.repository_id !== '1342799409' ||
      p.repository_owner_id !== '83163288' || p.ref !== 'refs/heads/main' || p.ref_type !== 'branch' ||
      !SUBJECTS.has(p.sub ?? '') ||
      p.workflow_ref !== 'Carneteg/Project-Zeus/.github/workflows/zeus-readback.yml@refs/heads/main' ||
      p.event_name !== 'workflow_dispatch' || typeof p.run_id !== 'string' || !/^[1-9][0-9]{0,19}$/.test(p.run_id) || typeof p.sha !== 'string' || !/^[a-f0-9]{40}$/.test(p.sha) ||
      typeof p.exp !== 'number' || typeof p.iat !== 'number' || p.exp - p.iat > 600) throw new Error('identity_denied');
  return {run_id:p.run_id,sha:p.sha};
}
