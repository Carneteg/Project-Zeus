"""Offline SQL generation for #699. No credentials, connection or apply path.

Snapshots contain function source, owner, raw ACL and index definitions, never
table data or secret values. Review generated SQL before a separately approved
forward migration. Capture before AND after each installation step.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path


def lit(value):
    return "'" + value.replace("'", "''") + "'"


def ident(value):
    return '"' + value.replace('"', '""') + '"'


def scope(sql):
    # Include dynamic fixture replacements, not just CREATE FUNCTION headers.
    functions = set(re.findall(r'\bcreate\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*\(', sql, re.I))
    functions.update(re.findall(r"pg_get_functiondef\s*\(\s*'(?:public\.)?([a-z_][a-z0-9_]*)\(", sql, re.I))
    indexes = set(re.findall(r'\bcreate\s+index\s+(?:if\s+not\s+exists\s+)?([a-z_][a-z0-9_]*)', sql, re.I))
    return {'functions': sorted(x.lower() for x in functions), 'indexes': sorted(x.lower() for x in indexes)}


def snapshot_sql(target):
    """One read-only catalog snapshot; schema-qualified identities, stable role names."""
    for group in ('functions', 'indexes'):
        if not isinstance(target.get(group), list) or any(not re.fullmatch('[a-z_][a-z0-9_]*', n) for n in target[group]):
            raise ValueError('invalid snapshot scope')
    fn = ','.join(lit(n) for n in target['functions']) or 'NULL'
    ix = ','.join(lit(n) for n in target['indexes']) or 'NULL'
    return """with f as (
 select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) args,
  pg_get_functiondef(p.oid) definition, pg_get_userbyid(p.proowner) owner,
  p.proacl::text acl,
  coalesce((select jsonb_agg(jsonb_build_object('grantee',case when a.grantee=0 then 'PUBLIC' else pg_get_userbyid(a.grantee) end,
    'grantor',pg_get_userbyid(a.grantor),'grantable',a.is_grantable) order by a.grantee,a.grantor,a.is_grantable)
    from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a), '[]'::jsonb) grants
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f' and p.proname in (%s)
), i as (
 select c.relname name, pg_get_indexdef(c.oid) definition, pg_get_userbyid(c.relowner) owner
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='i' and c.relname in (%s)
)
select jsonb_build_object('database',current_database(), 'scope',%s::jsonb,
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',proname,'args',args,'definition',definition,
   'owner',owner,'acl',acl,'grants',grants) order by proname,args) from f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(to_jsonb(i) order by name) from i),'[]'::jsonb));""" % (fn, ix, lit(json.dumps(target, sort_keys=True)))


def digest(snapshot):
    return hashlib.sha256(json.dumps(snapshot, sort_keys=True, separators=(',', ':')).encode()).hexdigest()


def assertion(snapshot, message):
    query = snapshot_sql(snapshot['scope']).rstrip(';')
    # Guard compact metadata/definition hashes, while keeping complete source
    # in the actual restore statements. Do not duplicate all bodies twice.
    expected = {'database': snapshot['database'], 'scope': snapshot['scope'],
                'functions': [{k: (hashlib.md5(f[k].encode()).hexdigest() if k == 'definition' else f[k])
                               for k in ('name', 'args', 'owner', 'acl', 'definition')} for f in snapshot['functions']],
                'indexes': [{**i, 'definition': hashlib.md5(i['definition'].encode()).hexdigest()} for i in snapshot['indexes']]}
    projection = """select jsonb_build_object('database',x->'database','scope',x->'scope',
 'functions',coalesce((select jsonb_agg(jsonb_build_object('name',f->'name','args',f->'args','owner',f->'owner',
 'acl',f->'acl','definition',md5(f->>'definition')) order by (f->>'name') collate "C",f->>'args') from jsonb_array_elements(x->'functions') f),'[]'::jsonb),
 'indexes',coalesce((select jsonb_agg(jsonb_build_object('name',i->'name','owner',i->'owner',
 'definition',md5(i->>'definition')) order by (i->>'name') collate "C") from jsonb_array_elements(x->'indexes') i),'[]'::jsonb)) from (%s) q(x)""" % query
    # Dollar delimiter is absent from catalog SQL (which contains no bodies).
    return "do $guard699$ declare actual jsonb; begin\nselect x into actual from (%s) q(x);\nif actual is distinct from %s::jsonb then raise exception %s; end if;\nend $guard699$;" % (projection, lit(json.dumps(expected, sort_keys=True)), lit(message))


def restore_sql(before, after):
    """Fail-closed restoration of the captured scope, guarded at both ends.

    Do not edit pg_catalog or use DROP CASCADE to force ACL/dependency parity.
    A NULL ACL that needs rewriting is intentionally unsupported: legal GRANT
    cannot reproduce the raw NULL catalog representation while preserving OIDs.
    """
    if before['scope'] != after['scope'] or before['database'] != after['database']:
        raise ValueError('different scope or database')
    old = {(f['name'], f['args']): f for f in before['functions']}
    new = {(f['name'], f['args']): f for f in after['functions']}
    if not old.keys() <= new.keys():
        raise ValueError('candidate removed or changed an existing function signature')
    if not {i['name'] for i in before['indexes']} <= {i['name'] for i in after['indexes']}:
        raise ValueError('candidate removed a baseline index')
    statements = ['-- #699 forward recovery. No history, reservations or task rows are deleted.',
                  '-- before sha256 ' + digest(before), '-- after sha256 ' + digest(after),
                  assertion(after, '699 recovery source state changed; stop')]
    for key, f in old.items():
        if f == new[key]:
            continue
        if f['acl'] is None and f['acl'] != new[key]['acl']:
            raise ValueError('NULL ACL restoration needs separate dependency-reviewed treatment')
        signature = 'public.' + ident(f['name']) + '(' + f['args'] + ')'
        statements += [f['definition'].rstrip(';\n') + ';', 'alter function %s owner to %s;' % (signature, ident(f['owner']))]
        if f['acl'] != new[key]['acl'] or f['owner'] != new[key]['owner']:
            # Revoke every grantee on either side; preserve grantor and options.
            roles = sorted({g['grantee'] for g in f['grants'] + new[key]['grants']} | {'PUBLIC'})
            for role in roles:
                statements.append('revoke all on function %s from %s;' % (signature, role if role == 'PUBLIC' else ident(role)))
            # Owner grants first, then grants issued by other roles.
            grants = sorted(f['grants'], key=lambda g: g['grantor'] != f['owner'])
            for g in grants:
                statements += ['set local role %s;' % ident(g['grantor']),
                               'grant execute on function %s to %s%s;' % (signature,
                                'PUBLIC' if g['grantee'] == 'PUBLIC' else ident(g['grantee']),
                                ' with grant option' if g['grantable'] else ''), 'reset role;']
    old_indexes = {i['name']: i for i in before['indexes']}
    for index in after['indexes']:
        if index['name'] in old_indexes:
            if index != old_indexes[index['name']]:
                raise ValueError('existing index changed; explicit dependency-reviewed recovery required')
        else:
            statements.append('drop index public.%s restrict;' % ident(index['name']))
    extra = ['public.' + ident(f['name']) + '(' + f['args'] + ')' for k, f in new.items() if k not in old]
    if extra:
        # SQL function dependencies may require multiple passes; RESTRICT
        # refuses any unaccounted external dependency, rolling back everything.
        statements.append("""do $drop699$
declare pending text[] := array[%s]; signature text; remaining text[]; progressed boolean;
begin
 loop
  remaining := array[]::text[]; progressed := false;
  foreach signature in array pending loop
   begin execute 'drop function ' || signature || ' restrict'; progressed := true;
   exception when dependent_objects_still_exist then remaining := array_append(remaining,signature);
   end;
  end loop;
  exit when cardinality(remaining)=0;
  if not progressed then raise exception '699 recovery has external dependencies; stop'; end if;
  pending := remaining;
 end loop;
end $drop699$;""" % ','.join(lit(s) for s in extra))
    statements.append(assertion(before, '699 recovery did not reproduce original definitions/owner/ACL/indexes'))
    # No BEGIN/COMMIT: caller owns transaction and existing dry-run guards.
    return '\n\n'.join(statements) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    capture = sub.add_parser('snapshot-sql')
    capture.add_argument('migration', nargs='+', type=Path)
    restore = sub.add_parser('restore-sql')
    restore.add_argument('before', type=Path)
    restore.add_argument('after', type=Path)
    args = parser.parse_args()
    if args.command == 'snapshot-sql':
        print(snapshot_sql(scope('\n'.join(p.read_text() for p in args.migration))))
    else:
        print(restore_sql(json.loads(args.before.read_text()), json.loads(args.after.read_text())))


if __name__ == '__main__':
    main()
