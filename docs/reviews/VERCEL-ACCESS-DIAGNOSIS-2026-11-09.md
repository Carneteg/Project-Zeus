# Vercel read-only diagnosis, 2026-11-09 14:49 UTC

## Conclusion

The current MCP connection can see the expected team but cannot see its known project or deployments. The failure is not explained by a missing `dpl_` prefix, project ID vs name, or team ID vs slug. Resource-level visibility/authorization is the leading explanation; the exact missing grant or backend policy is not exposed by the responses. Do not assert that a refresh, SSO consent, or reconnection is proven to fix this.

The shell failure is separate: Envoy rejects HTTPS CONNECT before the production server is contacted. It is not an HTTP response from the deployed app and says nothing about Vercel deployment protection, app routing, or production availability.

## Fresh evidence

- `get_team(team_PuWBYrjpPCi6WVCNAvUazNJY)` succeeds: slug `tobiascarneteg-5898s-projects`.
- `list_teams(limit:100)` returns this single team.
- `list_projects(teamId, limit:100)` without search or Git filters returns `projects:[]`, pagination count 0.
- `get_git_deployment_context({})` returns the same Pro team, `linkedProjects:[]`, `originConnections:[]`.
- `get_project(idOrName:prj_1bGqftFADWn2VyXhlhGSPTvPK3HX, teamId)` returns 404, request `iad1:fra1:iad1:sfo1::tscws-1794235728928-0a42de48d436`.
- `get_project(idOrName:project-zeus-sites-admin, slug:tobiascarneteg-5898s-projects)` returns 404, request `iad1:fra1:iad1:sfo1::lt565-1794235753556-60d5b3982dfc`.
- `get_deployment` with explicit team and bare `Fa27WkW3D5wRyTftFZ4B6oSRK3NS` returns 404, request `iad1:fra1:iad1:sfo1::mtqmm-1794235728826-76e655fe3f22`.
- Same lookup with `dpl_Fa27WkW3D5wRyTftFZ4B6oSRK3NS` returns 404, request `iad1:fra1:iad1:sfo1::grjbz-1794235728903-9c38e4212b82`.
- `list_deployments(teamId, projectId, limit:1)` returns 403 `forbidden`, `action:list`, `resource:deployment`, request `iad1:fra1:iad1:sfo1::q5lz4-1794235736075-2c36dd1bd170`. Tool recovery explicitly says no automatic fix is known, remediation actor unknown/action none, and not to assume reauthentication fixes it.
- `curl --head --max-time 15 https://project-zeus-sites-admin.vercel.app` exits 56: `CONNECT tunnel failed, response 403`; response `server:envoy`, at 14:49:33 UTC. No origin HTTP response received.
- Vercel CLI is absent from PATH. Neither VERCEL_TOKEN nor Vercel-named environment credentials are present. Standard CLI auth files do not exist. No CLI fallback credential is available in this environment.
- `gh api .../commits/f6165a5/status` also fails Forbidden from this shell; no fresh GitHub status is claimed from that attempt. Parent's connected GitHub evidence remains separate.

## Existing authorized paths and smallest remedy

1. Existing Git integration remains the production deployment path. Preserve the exact SHA + sites-admin-specific successful GitHub deployment status; canceled admin/ship statuses are not proof of sites-admin serving. This establishes reported deployment completion, not actual production alias content.
2. For full verification, use an already authenticated Vercel dashboard/browser session: confirm project ID, Root Directory `sites-admin`, production deployment SHA, READY state and alias assignment, then inspect `/v3/` content/version and required browser flows. This changes no scopes or keys.
3. Inspect the connected app's existing grants in the owner's Vercel account for this exact team/project. If the resource is excluded, correcting that existing connection grant is the smallest administrative remedy, but no evidence currently identifies the precise exclusion. Do not create a replacement project or rotate credentials speculatively.
4. `authorize_team_access` is documented for missing team grant or expired SSO, but neither condition is established by this generic forbidden response. It requires user interaction and was not invoked.
5. MCP `web_fetch_vercel_url` and `get_access_to_vercel_url` create/reuse a share link, so they are not strictly read-only fallbacks. They were not invoked under this task's no-mutation instruction.

Repository bindings: `docs/cloud/VERCEL-FORHANDSVISNING.md` and `cloud/vercel_forhandsvisning.py` document the same known project/team. The dedicated GitHub environment token is intentionally not exposed here and should not be extracted for diagnostics. Preview workflow must not be repurposed into a production mutation to work around missing MCP visibility.

No source, token, scope, app grant, Vercel project, alias, deployment, or production configuration was changed. Internal analysis only.
