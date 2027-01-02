#!/usr/bin/env python3
"""H1 A/B proof using the real legacy views/function in a disposable local DB.

The 184 green suites are synthetic fixtures. No production connection, real
suite performance claim, native pg_cron, or deployment. Requires local Docker.
The historical before-version is a checked-in fixture, also on shallow CI clones.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import time
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[3]
PACKAGE = pathlib.Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--evidence', type=pathlib.Path, required=True)
    parser.add_argument('--image', choices=('postgres:16-alpine', 'postgres:17.6-alpine'),
                        default='postgres:17.6-alpine')
    args = parser.parse_args()
    name = 'zeus-nightfix-legacy-' + uuid.uuid4().hex[:10]
    report = {'image': args.image, 'network': 'none', 'production_calls': 0,
              'real_legacy_consumers': True, 'synthetic_suites': 184, 'checks': []}

    def run(argv, **kw):
        return subprocess.run(argv, text=True, capture_output=True, timeout=120, **kw)

    def sql(text, ok=True, database='zeus_selftest_legacy'):
        # Large migration fixtures use stdin; pass commands remain one message.
        large = len(text.encode()) > 60000
        argv = ['docker', 'exec'] + (['-i'] if large else [])
        argv += [name, 'psql', '-U', 'postgres', '-d', database,
                 '-XqAt', '-v', 'ON_ERROR_STOP=1']
        p = run(argv, input=text) if large else run(argv + ['-c', text])
        if ok and p.returncode:
            raise AssertionError(p.stderr[-2500:])
        return p

    def value(text):
        return sql(text).stdout.strip()

    def check(label, result):
        if not result:
            raise AssertionError(label)
        report['checks'].append(label)

    # Only the owner-bound reader is invoked, inside the disposable local DB.
    observe = """
      set request.jwt.claims='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
      select jsonb_build_object(
        'drift',(select x->>'lage' from jsonb_array_elements(zeus_driftstatus()->'delar')x
                 where x->>'del'='sjalvtester'),
        'day',(select sjalvtester_ok from zeus_drift_dygn
               where dag=(now() at time zone 'Europe/Stockholm')::date),
        'audit',(select lage from zeus_audit where niva='zeus' and kontroll='sjalvtester'),
        'suite_rows',(select count(*) from zeus_natt.result),
        'controls',(select count(*) from zeus_selftest_logg where funktion='zeus_natt_pass'));
    """

    def observation():
        return json.loads(value(observe).splitlines()[-1])

    def empty_logs():
        sql('delete from zeus_natt.result; delete from zeus_natt.pass; delete from zeus_selftest_logg;')

    prefix = "SET statement_timeout='120s';BEGIN;SELECT zeus_natt.start();COMMIT;"
    step = 'BEGIN;SELECT zeus_natt.step();COMMIT;'
    try:
        p = run(['docker', 'run', '-d', '--rm', '--network', 'none', '--name', name,
                 '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', args.image,
                 '-c', 'jit=off', '-c', 'listen_addresses='])
        check('local networkless container started', p.returncode == 0)
        for _ in range(120):
            logs = run(['docker', 'logs', name])
            if 'PostgreSQL init process complete' in logs.stdout + logs.stderr:
                if sql('select 1', ok=False, database='postgres').returncode == 0:
                    break
            time.sleep(.15)
        else:
            raise AssertionError('readiness timeout')
        sql('create role anon;create role authenticated;create role service_role bypassrls;'
            'create role authenticator noinherit;grant anon,authenticated,service_role to authenticator;',
            database='postgres')
        sql('create database zeus_selftest_legacy;', database='postgres')
        sql((ROOT / 'tests/db/supabase_stubs.sql').read_text())
        deferred = (276, 279, 280, 281, 285, 287, 294, 295, 297, 299, 302, 303, 325, 326, 332, 333, 335, 336, 338, 339, 337, 340, 341, 342, 343, 344, 345, 346, 347, 348, 349, 350, 352, 353, 354, 355, 356, 357, 358, 363, 364, 365, 366, 367, 373, 375)
        later, pending, done = {}, [], set()

        def apply(path):
            text = re.sub(r'^create extension if not exists pg_cron;$', '-- local cron stub',
                          path.read_text(), flags=re.M)
            sql(text)
            done.add(int(path.name[:3]))
            for dependency, waiting in list(pending):
                if dependency in done:
                    pending.remove((dependency, waiting))
                    apply(waiting)

        for path in sorted((ROOT / 'supabase/migrations').glob('[0-9][0-9][0-9]_*.sql')):
            number = int(path.name[:3])
            if number == 322:
                # 322 is this package numbered; the probe installs runner.sql itself on the base before it.
                continue
            if number in (341, 344):
                # 341 requires 322's zeus_natt.pass/result, which this probe only creates later via runner.sql.
                # 341 reads the night pass and does not touch the three legacy consumers measured here; 344 only
                # changes 341's registry and requires 341.
                continue
            if number == 343:
                # 343 requires 341 (zeus_halsa), which this probe never installs (see above).
                # 343 adds the smoke-test sandbox and does not touch the three legacy consumers measured here.
                continue
            if number == 350:
                # 350 requires 343 (zeus_rokprov_projekt), which this probe never installs (see above).
                # 350 only changes the baseline gates for that sandbox, not the three legacy consumers measured here.
                continue
            if number == 352:
                # 352 requires 350, which this probe never installs (see above). 352 changes the baseline material
                # for idea projects without a repo, not the three legacy consumers measured here.
                continue
            if number == 354:
                # 354 requires 337, 345 and 346 in production order; it changes only the baseline retry after an owner's
                # yes, not the three legacy consumers measured here.
                continue
            if number == 355:
                # 355 requires 343 and 350, which this probe never installs (see above). 355 only lets selftest
                # fixtures past the project slot cap, not the three legacy consumers measured here.
                continue
            if number == 463:  # Requires the production-shaped base in produktforslag_433.sh.
                continue
            if number == 356:
                # 356 requires 343 (zeus_selftest_rokprov_343, zeus_rokprov_projekt) and 355, which this probe never
                # installs (see above). 356 changes the planning retry after a rejected plan format, not the three
                # legacy consumers here.
                continue
            if number == 365:
                # 365 requires 343 (zeus_rokprov), 339 and 273's candidate gate, which this probe never installs (343, see
                # above). 365 only adds the build order's PR/SHA submission overload and the review blocker RPC, not the
                # three legacy consumers measured here.
                continue
            if number == 357:
                # 357 checks the md5 of 262's, 230's, 195's and 045's self-tests, the two grind views, zeus_steg_auto_max
                # and zeus_stoppforslag, which this probe's chain does not reproduce. 357 only changes the phase gate, the
                # automatic step limit and the stop proposals, not the three legacy consumers measured here.
                continue
            if number == 363:
                # 363 requires 353 and checks the md5 of the plan goal and of 353's model choice, which this probe only
                # installs later (353 is deferred) and without the production routing data. 363 only routes planning
                # and investigations to the strongest model within a daily cap, not the three legacy consumers
                # measured here.
                continue
            if number == 364:
                # 364 checks the md5 of 212's fill and 042's retry guard and runs its self-test, which needs the full
                # production chain (343, 350, 355, 357). 364 only adds the work distributor, not the three legacy
                # consumers measured here.
                continue
            if number == 366:
                # 366 checks the md5 of 265's zeus_avsikt_tolka, zeus_avsikt_svar and zeus_avsikt_fraga and replaces them
                # (how the owner's answer about intent is read). It does not touch the three legacy consumers measured
                # here.
                continue
            if number == 383:
                # X6 patches 333's plan reader, which is installed later by this probe.
                # Repository provisioning and approval are outside its three legacy readers.
                continue
            if number in (370, 371, 372):
                # 370–372 require 367's isolated production-shaped chain and do not touch these legacy readers.
                continue
            if number == 367:
                # 367 checks the md5 of the plan gate, the stop sweep, the project state, the pulse and three self-tests
                # and runs its own self-test, which needs the full production chain. It replans a stopped build part
                # and does not touch the three legacy consumers measured here.
                continue
            if number == 462:  # Requires the production-shaped base in beslut_utfall_440.sh.
                continue
            if number in (475, 492):  # X7: 492 patches the function installed by 475.
                continue
            if number == 476:  # X7
                continue
            if number == 482:  # X7
                continue
            if number == 373:
                # 373 (368 struck and rewritten as 373) checks the md5 of 273's probe completion and candidate gate and runs its own self-test, which needs
                # the full production chain. It records reviewer approvals and does not touch the three legacy consumers
                # measured here.
                continue
            if number == 375:
                # 375 (the role log) puts triggers on 343's zeus_rokprov, which this probe never installs (see above), and
                # runs its own self-test, which needs the full production chain. It only writes rows to its own table
                # zeus_rollhandelse and does not touch the three legacy consumers measured here.
                continue
            if number == 388:
                # 388 requires 357 (zeus_steg_auto_max and 357's self-tests, checked by md5), which this probe defers, and
                # 385's idea intake. 388 only changes the idea intake, the project build status and the automatic step
                # to Bygge, not the three legacy consumers measured here.
                continue
            if number == 400:
                # 400 checks the md5 of eight functions from 356, 370, 376 and 388 (388 is deferred above), so its check at
                # the top stops in this probe. 400 only changes the delivery receipt, planning and the project budget gate,
                # not the three legacy consumers measured here.
                continue
            if number == 386:
                # 386 requires 352 (352's zeus_pastaende_kontroll and zeus_selftest_underlag_ide_352, checked by md5),
                # which this probe never installs (see above). 386 only retries a rejected baseline analysis and lets the
                # current state cite the idea's demand excerpt, not the three legacy consumers measured here.
                continue
            if number == 401:
                # 401 (the project pulse and per-project service register) checks at the top that 273's connection actions,
                # 376's delivery receipts, the stop guard and other production tables and columns exist, which this probe's
                # base does not reproduce with certainty. 401 only adds its own table, functions, an answer trigger and a
                # cron job, and does not touch the three legacy consumers measured here.
                continue
            if number == 404:
                # 404 requires 401's and 403's production sources (checked at its top: zeus_projektpuls_401, 403's
                # threshold and hindrance by md5), and both are skipped above. 404 only classifies new waiting rows in the
                # owner's queue by bunt prefix and adds lost_av to zeus_arende, not the three legacy consumers measured here.
                continue
            if number == 407:
                # 407 (removal week, Tobias 2026-12-04) unschedules four pg_cron jobs, checks the md5 of 341's, 357's and
                # 388's functions and self-tests (341 and 357 are deferred above, 388 is skipped) and requires the
                # production jobs in cron.job. 407 only turns off watchers that open tickets and the phase gate, not the
                # three legacy consumers measured here.
                continue
            if number == 405:
                # 405 checks the md5 of 262's zeus_workflow_dispatch and 332's zeus_projekt_infra_ta and runs its own
                # self-test, which needs the production chain (334's mandate, 332's start readiness). 405 only starts the
                # provisioning workflow for a new project whose infrastructure waits, not the three legacy consumers
                # measured here.
                continue
            if number == 403:
                # 403 replaces 401's zeus_projektpuls_401 (checked by md5) and reads 272's and 269's cards; 401 is skipped
                # above, so its check at the top stops in this probe. 403 only closes stale technical cards in the owner's
                # queue and reconciles small model costs, not the three legacy consumers measured here.
                continue
            if number == 399:
                # 399 requires the production sources of 279's connection gate, 386 and 335's self-test (checked by md5),
                # which this probe's base does not reproduce. 399 only changes how a reconcile blocks model connections
                # and the baseline retry sweep, not the three legacy consumers measured here.
                continue
            if number == 408:
                # 408 requires 404's barrier on zeus_agarbeslut (checked at its top, with the md5 of the owner-session
                # check and the baseline, intent, plan and budget answer paths), and 404 is skipped above. 408 only lets the owner's yes on the idea card count as
                # Proceed, intent and plan approval for the same project, not the three legacy consumers measured here.
                continue
            if number == 409:
                # 409 requires 253, 261, 273, 356, 363 and 400 and checks the md5 of the planning functions it replaces
                # (356's retry, the next-plan sweep, the plan entry and 400's self-test); 400 is skipped above, so its check
                # at the top stops in this probe. 409 only classifies technical planning stops and keeps the case with Zeus,
                # not the three legacy consumers measured here.
                continue
            if number == 410:
                # 410 checks the md5 of 390's step, 357's view zeus_fasgrind_status and the self-tests of 230, 253, 262 and
                # 388 it amends (357 and 388 are deferred or skipped above), so its check at the top stops in this probe.
                # 410 only changes how the project manager (390) treats owner cards, the time before the first plan and the
                # launch gate's product proof, not the three legacy consumers measured here.
                continue
            if number == 418:
                # 418 checks the md5 of 185's zeus_byggorder_starta, 280's zeus_moln_bygge_start and the exact plan status
                # check before it changes them, and is tested on its own production-shaped base
                # (tests/db/plan_sparr_418.sh). 418 only adds the owner's plan block (status sparrad), a guard in the build
                # start and a clean abort in the cloud start, not the three legacy consumers measured here.
                continue
            if number == 419:
                # 419 requires 418 (skipped above) and is tested on its own production-shaped base
                # (tests/db/felko_omkorning_419.sh). It only adds new functions that rerun a build task from the error
                # queue once the files its blocked attempt was missing are on the project's main, not the three legacy
                # consumers measured here.
                continue
            if number == 428:
                # 428 requires 363 (deferred above) and checks the md5 of 363's zeus_kritisk_kvar and reservation guard at
                # its top; it is tested on its own production-shaped base (tests/db/kritisk_pottar_428.sh). It only splits
                # 363's daily Opus cap into a build-plan pot and a loop pot, not the three legacy consumers measured here.
                continue
            if number == 447:
                # 447 requires 399 and 427, which are absent here. It does not change the three legacy readers.
                # Exercise it after 427 on the isolated base in tests/db/omplanering_baslinje_427.sh.
                continue
            if number == 427:
                # 427 requires 424 (skipped below) and checks the md5 of 367's replanning, 339's handling, the baseline gate
                # and two self-tests at its top; it is tested on its own production-shaped base
                # (tests/db/omplanering_baslinje_427.sh). It only lets 367 replan a stopped part of a project with a
                # baseline and keeps 339 from asking the owner about a builder's stop, not the three legacy consumers
                # measured here.
                continue
            if number == 472:  # Requires the complete X7 chain (incidentprov_907.sh).
                continue
            if number == 473:  # X7
                continue
            if number == 464:  # Requires the production-shaped base in produktforslag_433.sh.
                continue
            if number == 424:
                # 424 requires 419 (skipped above) and checks the md5 of 339's attempt gate, the plan gate, the stop watch and
                # seven self-tests at its top;
                # it is tested on its own production-shaped base (tests/db/tekniskt_stopp_424.sh). It only stops a build
                # order whose builder said it cannot be built, so that 367 replans it, not the three legacy consumers
                # measured here.
                continue
            if number == 426:
                # 426 requires 419 and 424 (skipped above) and checks the md5 of 189's approval path, 269 and 335's
                # self-test at its top; it is tested on its own production-shaped base (tests/db/teknisk_omplanering_426.sh).
                # It answers yes on a replanned build plan within the old plan's goal, criteria and cost, not the three
                # legacy consumers measured here.
                continue
            if number == 412:
                # 412 adds an hourly pg_cron job that moves a reconciled model connection (273) to its automatic control
                # probe after 403's pulse, and 403 is skipped above. It does not touch the three legacy consumers measured
                # here.
                continue
            if number == 411:
                # 411 checks the md5 of 279's zeus_granskare_valbar at its top, and 279 is deferred above, so its check stops
                # in this probe. 411 only answers false for a null reviewer without computing the reviewer candidates, not
                # the three legacy consumers measured here.
                continue
            if number in (415, 416, 417, 421):
                # 415 (QA role), 416 (council) and 417 (support) require 375, 376, 377 and 400 (skipped or deferred above),
                # so their checks at the top stop in this probe. They only add the new roles' own tables, triggers and
                # sweeps, not the three legacy consumers measured here. 421 changes only 416's council decision and
                # requires 416.
                continue
            if number == 420:
                # 420 (one source for the owner's numbers) checks at its top that 308/313's zeus_projektens_lage, the drift
                # status, zeus_halsa and other production views exist, which this probe's base does not reproduce with
                # certainty, and is tested on a copy of the chain (tests/db/agarlage_420.sh). 420 only adds a read RPC
                # and its helpers, not the three legacy consumers measured here.
                continue
            if number == 430:
                # 430 (role tasks in class granska get an eligible model) requires 415 (skipped above), so its check at
                # the top stops in this probe. It is tested on its own production-shaped base (tests/db/granska_roller_430.sh)
                # and only changes the candidate gate, not the three legacy consumers measured here.
                continue
            if number == 423:
                # 423 (support bug to verified fix) requires 185, 356, 367, 376, 404, 415 and 417 (skipped or deferred
                # above), so its check at the top stops in this probe. It is tested on its own production-shaped base
                # (tests/db/support_rattning_423.sh) and only adds its own table, triggers and sweep, not the three legacy
                # consumers measured here.
                continue
            if number == 425:
                # 425 (the project manager acts on technical stops) checks the md5 of 390's step and sweep, 377's guard and
                # decision trigger, 363's planning goal, the planning goal's source check and three self-tests it amends
                # (among them 410's), and requires 410 and 419 (skipped above), so its check at the top stops in this probe. It only changes how the project
                # manager is woken and acts and what the planning goal says about the project's own stops, not the three
                # legacy consumers measured here. It is tested on its own production-shaped base
                # (tests/db/projektledare_agerar_425.sh).
                continue
            if number == 461:  # Requires the production-shaped base in beslut_utfall_440.sh.
                continue
            if number == 480:  # X7
                continue
            if number == 481:  # X7
                continue
            if number == 485:  # X7, requires 466 and 433 (absent here)
                continue
            if number == 489:  # X7, requires 437 and 466 (absent here)
                continue
            if number == 440:
                # 440 (the project leader sees whether an earlier decision was carried out) patches 377's goal, 390's step
                # and 410's and 425's self-tests with md5 checks; 425 is skipped above, so its check at the top stops in
                # this probe. It is tested on 434's production-shaped base (tests/db/beslut_utfall_440.sh).
                continue
            if number == 434:
                # 434 (self-diagnosis when a project stands still) requires 363's zeus_kritisk_kvar (deferred above) and
                # 404's and 425's objects (skipped above), so its check at the top stops in this probe. It only adds its own
                # table, view, diagnosis and a ten-minute sweep, not the three legacy consumers measured here. It is tested
                # on its own production-shaped base (tests/db/stillestand_434.sh).
                continue
            if number == 448:
                # 448 replaces functions from 433, which is absent here. It does not change the three legacy readers.
                # Exercise it after 433 on the isolated base in tests/db/produktforslag_433.sh.
                continue
            if number == 433:
                # 433 (the product proposal before the next plan) requires 415, 426 and 431 (skipped above), so its check
                # at the top stops in this probe. It only adds triggers for the planning task, the owner's plan card and
                # notices, behind 431's switch, not the three legacy consumers measured here. It is tested on its own
                # production-shaped base (tests/db/produktforslag_433.sh).
                continue
            if number == 439:
                # 439 (one retry after a rejected [KRITISK] plan in the top class's family) replaces 409's
                # zeus_plan_omforsok_356 and 400's and 409's self-tests with md5 checks and requires 356, 400 and 409
                # (skipped or deferred above), so its check at the top stops in this probe. It only changes when a
                # rejected plan proposal may be retried, not the three legacy consumers measured here. It is tested on
                # 409's production-shaped base (tests/db/kritisk_omforsok_439.sh).
                continue
            if number in (502, 509):
                # Installed and tested with 445 in tests/db/flodesprov_437.sh.
                continue
            if number in (437, 445):
                # 445 requires 437 and runs in the same production-shaped test below.
                # 437 (flow tests against the published address, behind the switch flodesprov.aktiv) checks the md5 of
                # three of 400's functions and requires 400 (deferred above), so its check at the top stops in this probe.
                # It only adds FLÖDE requirements behind its switch, not the three legacy consumers measured here. It is
                # tested on 400's production-shaped base (tests/db/flodesprov_437.sh).
                continue
            if number == 444:
                # 444 (class test for the proposal panel) places its tasks through 415's role path, which is not in this
                # probe, so its check at the top stops here. It does not touch the three legacy consumers measured here.
                # It is tested on 416's production-shaped base with 415 (tests/db/forslagsprov_444.sh).
                continue
            if number == 449:
                # 449 (the class test picks granska only for an approved model) rewrites three of 444's functions with
                # an md5 check and requires 444 (skipped above), so its check at the top stops here. It does not touch
                # the three legacy consumers measured here. It is tested with 415 and 444 (tests/db/forslagsprov_449.sh).
                continue
            if number == 450:
                # 450 (the proposal panel in shadow mode) requires 415, 431, 444 and 449, so its check at the top
                # stops here. It does not touch the three legacy consumers measured here. It is tested on the same
                # base (tests/db/forslagspanel_450.sh).
                continue
            if number == 456:
                # The planning chain (425-427 and 440) is absent here. 456 does not touch the legacy readers.
                # Exercise project isolation on the complete planning base in tests/db/rolltexter_452.sh.
                continue
            if number == 533:  # Locks the merge watch source from 395 onwards, tested in X7.
                continue
            if number == 518:  # Requires 510 and 516, tested in X7.
                continue
            if number == 519:  # Requires 513, tested in X7.
                continue
            if number == 520:
                # The daily budget pots from 363 and 428 are absent here. Covered by X7 (tests/db/planering_fable_520.sql).
                continue
            if number == 522:
                continue  # X7 budgetvakt_522.sql
            if number == 516:
                # The planning checks from 506 and the bank from 510 are absent here. Covered by X7.
                continue
            if number == 510:
                # Requires 456; its dedicated PG16 tests run after 456 in rolltexter_452.sh.
                continue
            if number == 486:
                # 486 needs a supported role source; its dedicated PG16 probe covers 452, 466 and 485.
                continue
            if number == 498:
                # 498 replaces 433's planning brief (433 is absent here); tests/db/produktforslag_433.sh covers it.
                continue
            if number == 495:
                # 495 needs 494's role source; its dedicated PG16 probe in tests/db/rolltexter_452.sh covers it.
                continue
            if number == 505:
                # 505 needs 494's brief source; its dedicated PG16 probe in tests/db/rolltexter_452.sh covers it.
                continue
            if number == 494:
                # 494 needs 493's role source; its dedicated PG16 probe in tests/db/rolltexter_452.sh covers it.
                continue
            if number == 493:
                # 493 needs 485's role source (or 486's); its dedicated PG16 probe in tests/db/rolltexter_452.sh covers both.
                continue
            if number == 452:
                # 452 (role texts that say what the mechanism does) checks the md5 of 415's, 416's and 433's role
                # packages and 433's brief, and requires 415, 416, 421 and 433 (skipped above), so its check at the top
                # stops here. It does not touch the three legacy consumers measured here. It is tested on 433's
                # production-shaped base (tests/db/rolltexter_452.sh).
                continue
            if number == 453:
                # 453 (monthly subscriptions in Stripe) replaces 089's zeus_stripe_handelse after an md5 check of the
                # production source. It does not touch the three legacy consumers measured here. It is tested on a
                # production-shaped base (tests/db/stripe_abonnemang_453.sh).
                continue
            if number == 460:  # Requires the production-shaped base in beslut_utfall_440.sh.
                continue
            if number == 474:  # X7
                continue
            if number == 457:
                # 457 (refund of a subscription's first month) requires 453 (skipped above), so its check at the top
                # stops here. It does not touch the three legacy consumers measured here. It is tested on 453's
                # production-shaped base (tests/db/stripe_forsta_manad_457.sh).
                continue
            if number == 455:
                # 455 (the owner state within the API time limit) rewrites 341's zeus_halsa_cron_jobb and 420's
                # zeus_agarlage with an md5 check and requires 420 (skipped above), so its check at the top stops here.
                # It does not touch the three legacy consumers measured here. It is tested on 420's production-shaped
                # base (tests/db/agarlage_tid_455.sh).
                continue
            if number == 496:
                # 496 (owner questions count as waiting in the project state) rewrites 313's zeus_projektens_lage and
                # the md5 locks in 367's, 424's and 427's self-tests. Here 339 is deferred and checks the md5 of
                # zeus_projektens_lage, so 496 must not run before it. It does not touch the three legacy consumers
                # measured here. It is tested on an X7 production-shaped base (tests/db/x7_lage.py, EFTER["496"]).
                continue
            if number == 497:
                # 497 (technical cases stay with the assistants) checks the md5 of functions from 426, 475 and 476,
                # which are skipped here. It is tested on an X7 production-shaped base (tests/db/x7_lage.py).
                continue
            if number == 499:
                # 499 (product proposals in the decision queue) only adds a branch to the view zeus_beslutsko. It does
                # not touch the three legacy consumers measured here. It is tested on an X7 production-shaped base
                # (tests/db/beslutsko_forslag_499.sql).
                continue
            if number == 500:
                # 500 replaces 433's cost-frame function (433 is absent here); tests/db/produktforslag_433.sh covers it.
                continue
            if number == 507:
                # 507 (the GitHub watchdog alarm limit) replaces one limit in 476's function, which is absent here. It
                # is tested on an X7 production-shaped base (tests/db/githubvakt_507.sql).
                continue
            if number == 511:
                # 511 (the standstill alarms become urgent) replaces the notice type in 476's function, which is absent
                # here. It is tested on an X7 production-shaped base (tests/db/stillestand_511.sql).
                continue
            if number == 512:
                # 512 (the whole gap in the planning context) edits 332's function, which is absent here. It is tested
                # on an X7 production-shaped base (tests/db/hela_gapet_512.sql).
                continue
            if number == 504:
                # The legacy base omits the 415 role sweep. X7 installs 504 after 466 and
                # exercises the sweep and rollback in tests/db/marknadsutkast_504.sql.
                continue
            if number == 506:
                # 506 (one bad row no longer stops the investigation sweep; night fixtures) checks the md5 of functions
                # from 383, 466, 476, 488, 489 and 497, which are absent here. It does not touch the three legacy
                # consumers measured here. It is tested on an X7 production-shaped base (tests/db/natt_506.sql).
                continue
            if number == 513:
                # 513 (the owner restarts a part stopped by a reviewer's factual error) requires 508 and edits 339's
                # function, which are absent here. It is tested on an X7 production-shaped base (tests/db/omstart_513.sql).
                continue
            if number == 514:
                # 514 (the prover uses the finished part before approval) requires 509, which is absent here. It adds one
                # setting and one read function. It is tested on an X7 production-shaped base (tests/db/provarloop_514.sql).
                continue
            if number == 515:
                # 515 (the owner restarts a part stopped by the publishing check) edits functions from 508 and 513, which
                # are absent here. It is tested on an X7 production-shaped base (tests/db/omstart_k1_515.sql).
                continue
            if number == 517:
                # 517 (the last release of a plan carries the delivery) replaces 390's receipt reader, which is absent
                # here. It is tested on an X7 production-shaped base (tests/db/slutrelease_517.sql).
                continue
            if number == 521:
                # 521 (Zeus restarts a stopped part once by itself) requires 513 and 515, which are absent here. It is
                # tested on an X7 production-shaped base (tests/db/sjalvstart_521.sql).
                continue
            if number == 529:
                continue  # X7 requires 343 and 375
            if number == 523:
                # 523 (stops found by the product tester) replaces functions from 508, 513, 515 and 521, which are absent
                # here. It is tested on an X7 production-shaped base (tests/db/provarstopp_523.sql).
                continue
            if number == 530:
                continue  # X7 requires 343 and 375
            if number == 524:
                # 524 (the planner is told which requirements remain) requires 498 and 500, which are absent here. It
                # is tested on an X7 production-shaped base (tests/db/planerarens_krav_524.sql).
                continue
            if number == 531:
                # 531 (private support trial for a paused project) requires 415 and 417. It is tested on an X7
                # production-shaped base (tests/db/support_privat_prov_531.sql).
                continue
            if number == 527:
                # 527 (only the owner approves plans) needs 408, 426 and 433 together. It is tested on an X7
                # production-shaped base (tests/db/planja_bara_agaren_527.sql).
                continue
            if number == 534:
                # Requires 532. Covered in X7 by tests/db/omplanering_rad_534.sql.
                continue
            if number == 536:
                # Requires 531. Covered in X7 by tests/db/supportprov_godkannande_536.sql.
                continue
            if number == 538:
                # Requires 476. Covered in X7 by tests/db/leadregister_538.sql.
                continue
            if number == 535:
                # Requires 516 and 518. Installation and rollback are tested in X7.
                continue
            if number == 537:
                # Requires 536. Covered in X7 by tests/db/supportprov_svarstext_537.sql.
                continue
            if number == 539:
                # Requires 456 and 534. Covered in X7 by tests/db/projektminne_539.sql.
                continue
            if number == 540:
                # Requires 450, 485 and 499. Covered in X7 by tests/db/forslagspanel_pm_540.sql.
                continue
            if number == 541:
                # Requires 452. Covered in X7 by tests/db/qa_kravbevis_541.sql.
                continue
            if number == 532:
                # 532 (fewer unnecessary owner questions) requires 497, 505, 519 and 524, which are absent here. It is
                # tested on an X7 production-shaped base (tests/db/farre_onodiga_fragor_532.sql).
                continue
            if number == 508:
                # 508 (the reviewer's factual errors reach the owner after the last round) requires 339, 343, 367, 424 and
                # 501, which are absent here. It adds one trigger and changes no existing function. It is tested on an X7
                # production-shaped base (tests/db/granskningens_utfall_508.sql).
                continue
            if number == 501:
                # 501 (a stopped build order creates no owner card) checks the md5 of 185's and 249's functions and
                # requires 339 and 367. It does not touch the three legacy consumers measured here. It is tested on an
                # X7 production-shaped base (tests/db/byggorder_utan_kort_501.sql).
                continue
            dependency = re.match(r'-- körs efter: (\d{3})$', path.read_text().splitlines()[0])
            if number in deferred:
                later[number] = path
            elif dependency and int(dependency[1]) not in done:
                pending.append((int(dependency[1]), path))
            else:
                apply(path)
        for number in deferred:
            if number in later:
                apply(later[number])
        check('full branch migrations applied for real legacy readers', not pending)
        sql("alter database zeus_selftest_legacy set cron.use_background_workers='off';")
        sql("""do $$begin for n in 1..184 loop
          execute format('create function public.zeus_selftest_review_%s() returns table(test text,ok bool,detalj text) language sql as %L',
            lpad(n::text,3,'0'), 'select ''synthetic green'',true,''ok''');
          end loop;end$$;""")
        sql("update zeus_installningar set varde='true' where nyckel='exekverare.molnet';insert into agent_workers(name,version,enabled)values('zeus-cloud',repeat('a',40),true)on conflict(name)do update set version=excluded.version,enabled=excluded.enabled;")
        old = (PACKAGE / 'historical-runner.fixture.txt').read_text()
        report['historical_before_sha256'] = hashlib.sha256(old.encode()).hexdigest()
        check('historical before-version loaded', report['historical_before_sha256'] ==
              'ba8cbda0471d67d9c7ba25e2ce58fc1f476c4160d53a829c00cb8374c271c633')
        candidate = (PACKAGE / 'runner.sql').read_text()

        def install(text):
            sql(text)
            # 184 synthetic suites plus the actual 226/299 profile inventory.
            catalog = value("select pg_get_functiondef('zeus_natt.catalog()'::regprocedure)")
            catalog = catalog.replace("p.proname like 'zeus\\_selftest\\_%'",
                                      "(p.proname like 'zeus\\_selftest\\_review\\_%' or p.proname in ('zeus_selftest_utforska_226','zeus_selftest_molnet_299'))")
            sql(catalog)
            check('fixture catalog has 184 synthetic and two context suites', value('select jsonb_array_length(zeus_natt.catalog())') == '186')

        install(old)
        check('old interrupted command really failed', sql(prefix + step * 60 + 'select 1/0;', ok=False).returncode != 0)
        before = observation()
        report['before_partial'] = before
        check('H1 reproduced in all three real consumers',
              before['drift'] == 'ok' and before['day'] is True and before['audit'] == 'ok'
              and before['suite_rows'] == 60)
        sql('drop schema zeus_natt cascade;delete from zeus_selftest_logg;')
        install(candidate)
        for label, message in [('partial60', prefix + step * 60 + 'select 1/0;'),
                               ('all_rows_without_finish', prefix + step * 186 + 'select 1/0;'),
                               ('watchdog', value('select zeus_natt.command()').replace(
                                   'SELECT zeus_natt.start(); COMMIT;',
                                   "SELECT zeus_natt.start(); COMMIT;UPDATE zeus_natt.pass SET deadline=clock_timestamp()+interval '1 second' WHERE status='running';"))]:
            empty_logs()
            check(label + ' really stops', sql(message, ok=False).returncode != 0)
            result = observation()
            report[label] = result
            check(label + ' red in all three real consumers',
                  result['drift'] == 'fel' and result['day'] is False and result['audit'] == 'fel')
        empty_logs()
        result = sql(value('select zeus_natt.command()'), ok=False)
        report['completed_assessment'] = json.loads(value('select zeus_natt.assessment(id)from zeus_natt.pass order by started_at desc limit 1'))
        check('complete command succeeds', result.returncode == 0)
        complete = observation()
        report['completed'] = complete
        check('complete pass green in all three real consumers', complete['drift'] == 'ok'
              and complete['day'] is True and complete['audit'] == 'ok')
        check('186 inventory entries and one explicit pass control', complete['suite_rows'] == 186 and complete['controls'] == 1)
        empty_logs()
        # Simulate the calendar boundary by aging only the test guard row.
        message = prefix + "update zeus_selftest_logg set kord_at=kord_at-interval '1 day' where funktion='zeus_natt_pass';" + step
        message += "select 'guards:'||count(*)||':'||bool_and(ok<totalt) from zeus_selftest_logg where funktion='zeus_natt_pass';"
        message += 'select 1/0;'
        p = sql(message, ok=False)
        check('guard created on both touched days and both red', 'guards:2:true' in p.stdout)
        report['cross_day_partial'] = observation()
        check('cross-day partial red today', report['cross_day_partial']['day'] is False)
        report['legacy_definitions_md5'] = json.loads(value("select jsonb_build_object('status',(select md5(prosrc) from pg_proc where oid='zeus_driftstatus()'::regprocedure),'day',md5(pg_get_viewdef('zeus_drift_dygn'::regclass,true)),'audit',md5(pg_get_viewdef('zeus_audit'::regclass,true)))"))
        report['candidate_sha256'] = hashlib.sha256(candidate.encode()).hexdigest()
        report['passed'] = True
    finally:
        run(['docker', 'rm', '-f', name])
        report['container_removed'] = name not in run(['docker', 'ps', '-a', '--format', '{{.Names}}']).stdout.splitlines()
        args.evidence.write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
