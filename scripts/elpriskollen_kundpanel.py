"""Prepare blind tasks and compare two independent offline Elpriskollen panel replays."""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path, PurePosixPath
import re

from cloud.elpriskollen_browser import CLOCK, fixture, means
from cloud.elpriskollen_panel_browser import load_snapshot, write_json


CATALOG = Path(__file__).resolve().parents[1] / "cloud" / "elpriskollen_panel_cases.json"
PROFILE_FIELDS = ("id", "customer_type", "technical_knowledge", "need", "budget", "patience",
                  "purchase_motivation", "concerns", "device", "prior_experience")
# Each phase has a condition. This project has no approved commercial or account workflows in the pilot.
JOURNEY = {
    "upptackt": "Vilande tills en godkänd ingång eller trafikkälla har valts.",
    "forsta_besok": "Aktiv vid första prisuppgiften i en ny anonym profil.",
    "utvardering": "Aktiv när besökaren jämför pris och sammanhängande tidsfönster.",
    "registrering": "Vilande tills godkänd produkt har testkonto och registreringsflöde.",
    "onboarding": "Aktiv vid första områdesvalet i ett nytt hushåll.",
    "kop": "Vilande tills mandat, checkout och testbetalning finns.",
    "anvandning": "Aktiv när ett hushåll läser dagens eller morgondagens pris.",
    "aterkomst": "Aktiv när en ny sida öppnas med föregående områdesval i samma profil.",
    "support": "Aktiv för produktens lokala besked om utebliven data.",
    "avslut": "Vilande tills ett faktiskt konto eller avtal har ett tillåtet testavslut.",
}


def participant_view(catalog, profile_id):
    profile, = (item for item in catalog["profiles"] if item["id"] == profile_id)
    fields = {field: profile[field] for field in PROFILE_FIELDS}
    if not all(isinstance(value, str) and value.strip() for value in fields.values()):
        raise ValueError("participant_fields_must_be_text")
    tasks = {item["id"]: item for item in catalog["tasks"]}
    assigned = profile["task_ids"]
    if (not isinstance(assigned, list) or not all(isinstance(key, str) and key in tasks for key in assigned)
            or len(set(assigned)) != len(assigned)):
        raise ValueError("invalid_task_assignment")
    private_tasks = []
    for key in assigned:
        instruction = tasks[key]["instruction"]
        if not isinstance(instruction, str) or not instruction.strip():
            raise ValueError("participant_instruction_must_be_text")
        private_tasks.append({"id": key, "instruction": instruction})
    return {"profile": fields, "tasks": private_tasks}


def validate_finding(finding, *, catalog=None, artifact_root=None):
    def nonempty(value):
        return isinstance(value, str) and bool(value.strip())
    if not isinstance(finding, dict) or finding.get("source") != "synthetic_panel":
        raise ValueError("invalid_finding_source")
    if finding.get("type") not in {"observed_functional_failure", "synthetic_preference", "unknown"}:
        raise ValueError("invalid_synthetic_finding_type")
    for field in ("profile_id", "task_id", "observed_response", "recorded_at_utc", "artifact_reference"):
        if not nonempty(finding.get(field)):
            raise ValueError("missing_" + field)
    if catalog is None:
        catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    assignments = {p["id"]: p["task_ids"] for p in catalog["profiles"]}
    if finding["task_id"] not in assignments.get(finding["profile_id"], ()):
        raise ValueError("unknown_or_unassigned_task")
    stamp = datetime.fromisoformat(finding["recorded_at_utc"].replace("Z", "+00:00"))
    if stamp.utcoffset() is None or stamp.utcoffset().total_seconds() != 0:
        raise ValueError("utc_time_required")
    reference = finding["artifact_reference"]
    artifact = PurePosixPath(reference)
    if (not re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9_./-]{0,255}", reference)
            or reference != artifact.as_posix() or any(part.startswith(".") for part in artifact.parts)
            or artifact.suffix not in {".png", ".json"}):
        raise ValueError("relative_artifact_required")
    if artifact_root is not None:
        root = Path(artifact_root).resolve(strict=True)
        file = root / artifact
        try:
            contained = file.resolve(strict=True).is_relative_to(root)
        except OSError:
            contained = False
        if not contained or file.is_symlink() or not file.is_file():
            raise ValueError("artifact_outside_evidence_directory")
    identity = finding.get("release_or_content_identity")
    if not isinstance(identity, str) or not re.fullmatch(r"(?:sha256:[a-f0-9]{64}|git:[a-f0-9]{40})", identity):
        raise ValueError("pinned_identity_required")
    if not isinstance(finding.get("action_trace"), list) or not finding["action_trace"] or not all(map(nonempty, finding["action_trace"])):
        raise ValueError("action_trace_required")
    if finding["type"] == "observed_functional_failure":
        if (finding.get("reproduced") is not True or not isinstance(finding.get("reproduction_steps"), list)
                or not finding["reproduction_steps"] or not all(map(nonempty, finding["reproduction_steps"]))):
            raise ValueError("independent_reproduction_required")


def prepare(catalog, out):
    out.mkdir(parents=True, exist_ok=True)
    views = [participant_view(catalog, item["id"]) for item in catalog["profiles"]]
    scenarios = []
    for view in views:
        profile = view["profile"]
        tasks = [task["id"] for task in view["tasks"]]
        scenarios.append({"id": profile["id"], "area": "SE2", "mobile": profile["device"] == "mobile",
                          "reload": "aterkomst" in tasks, "mode": "missing" if "saknat_morgondagspris" in tasks else "prices"})
        write_json(out / (profile["id"] + ".json"), view)
    write_json(out / "scenarios.json", scenarios)
    return scenarios


def price_mismatches(rendered, expected):
    observed = rendered["today_prices"]
    return [hour for hour, price in expected.items()
            if str(hour) not in observed or abs(observed[str(hour)] - price) > 0.051]


def assess(task, participant, mobile):
    if participant["status"] != "observed" or not participant.get("observation"):
        return "unknown", "Ofullständig webbläsarobservation."
    obs = participant["observation"]
    frame = obs["frames"][-1]
    result = frame["rendered"]
    if result["today_hours"] != 24 or obs["price_requests"] == 0:
        return "unknown", "Dagens läsbara timpriser eller prisanrop saknar verifierbart underlag."
    prices = means(fixture(CLOCK.date(), "SE2"), CLOCK.date())
    if task == "saknat_morgondagspris":
        if obs["selected_area"] != "SE2" or "SE2" not in obs.get("tomorrow_404_areas", []):
            return "unknown", "Morgondagens 404-svar för valt område saknar belägg."
        if not result["tomorrow_notice"]:
            return "unknown", "Inget entydigt läsbart morgondagsbesked kunde identifieras i denna profil."
        notice = result["tomorrow_notice"]
        time_matches = bool(re.search(r"(?:efter|från)\s+(?:kl(?:\.|ockan)?\s*)?13(?:[.:]00)?(?!\d|[.:]\d)", notice, re.I))
        wrong_hours = price_mismatches(result, prices)
        okay = result["tomorrow_hours"] == 0 and time_matches and not wrong_hours
        return ("observed" if okay else "deviation"), (
            f"{notice[:220]} Morgondagens timrader: {result['tomorrow_hours']}. Fel timpris i dag: {wrong_hours}.")
    if task == "aterkomst":
        if not obs["reloaded"] or obs["area_after_reload"] is None:
            return "unknown", "Återbesök eller synligt områdesval saknar underlag."
        wrong_hours = price_mismatches(result, prices)
        okay = obs["area_after_reload"] == "SE2" and not wrong_hours
        wrong_prices = {str(hour): result["today_prices"].get(str(hour)) for hour in wrong_hours}
        return ("observed" if okay else "deviation"), (
            f"Återbesöket visade {obs['area_after_reload']} och {result['today_hours']} läsbara timmar."
            f" Avvikande timpriser: {wrong_prices}.")
    if obs["selected_area"] != "SE2":
        return "unknown", "Områdesvalet kunde inte bekräftas."
    if task == "pris_eget_omrade":
        price = result["price_at_18"]
        if price is None:
            return "unknown", "Ingen identifierad läsbar prisrad för klockan 18."
        okay = abs(price - prices[18]) <= 0.051 and result["unit_visible"]
        if mobile:
            okay = okay and frame["viewport"]["viewport"] == 360 and frame["viewport"]["content"] <= 360
        display = "i timlistan" if result.get("source_profile") == "publicerade_dagslistor" else "i timtabellen"
        return ("observed" if okay else "deviation"), f"SE2, klockan 18: {price} {display}. Enhet synlig: {result['unit_visible']}. Bredd {frame['viewport']['content']} px."
    if task == "planera_tre_timmar":
        first = min(range(22), key=lambda h: sum(prices[h+i] for i in range(3)))
        hours = sorted(result.get("window_hours", []))
        if not hours:
            return "unknown", "Ett synligt sammanhängande tretimmarsfönster kunde inte identifieras säkert."
        okay = hours == list(range(first, first+3))
        method = result.get("window_evidence_method")
        if (method == "visible_day_summary" and result.get("source_profile") == "publicerade_dagslistor"
                and result.get("window_marking_visible") is None):
            response = f"I dagens synliga sammanfattning anges intervallet {hours[0]:02d}.00–{hours[-1]+1:02d}.00."
        elif (method == "table_row_markings" and result.get("source_profile") == "timtabeller"
              and result.get("window_marking_visible") is True):
            response = f"Visuellt markerade timrader i dagens tabell: {hours}."
        else:
            return "unknown", "En entydig läsbar sammanfattning eller synlig radmarkering saknas."
        return ("observed" if okay else "deviation"), response
    raise ValueError("unknown_task")


def verify_report(directory, manifest, profiles):
    report = json.loads((directory / "report.json").read_text(encoding="utf-8"))
    if (report["snapshot_sha256"] != manifest["snapshot_sha256"] or report["source_kind"] != manifest["source_kind"]
            or report["product_release_verified"] is not False or report["price_input"] != "local_1218_fixture"
            or [item["id"] for item in report["participants"]] != [p["id"] for p in profiles]):
        raise ValueError("replay_or_participant_identity_changed")
    for participant in report["participants"]:
        obs = participant["observation"]
        for frame in (obs or {}).get("frames", []):
            filename = frame["screenshot"]
            if not re.fullmatch(re.escape(participant["id"]) + r"-(start|area|reload)\.png", filename):
                raise ValueError("invalid_screenshot_reference")
            file = directory / filename
            if file.is_symlink() or hashlib.sha256(file.read_bytes()).hexdigest() != frame["screenshot_sha256"]:
                raise ValueError("screenshot_changed")
    return report


def qa_coverage(observations):
    """Panelen ger delbelägg. Fullständiga krav prövas på leveransen av QA."""
    gaps = {
        "K1": "Panelen kör fasta prisdata och verifierar inte hela den publicerade datakedjan.",
        "K2": "Panelen prövar tretimmarsfönstret men inte alla timmedel och markeringar.",
        "K3": "Besked om morgondagen täcker inte alla nätverksfel och promise-fel.",
        "K4": "Panelen saknar mottagarkvitto för sidvisningen i samma verifieringssession.",
        "K5": "Panelen kör inte npm test och kontrollerar inte alla externa bibliotek.",
    }
    rows = []
    for key, reason in gaps.items():
        evidence = [i for i, obs in enumerate(observations) if key in obs["criteria"]]
        rows.append({"id": key, "observationer": evidence, "orsak": reason})
    return rows


def summarize(catalog, snapshot, original, repeat, out, *, previous=None):
    if original.parent.resolve() != repeat.parent.resolve():
        raise ValueError("one_evidence_root_required")
    manifest, _ = load_snapshot(snapshot)
    first, second = [verify_report(directory, manifest, catalog["profiles"]) for directory in (original, repeat)]
    if original.resolve() == repeat.resolve() or first["run_id"] == second["run_id"]:
        raise ValueError("distinct_replay_required")
    report = {"product": "elpriskollen", "source_kind": manifest["source_kind"],
              "release_or_content_identity": "sha256:" + manifest["snapshot_sha256"] if manifest["status"] == "available" else None,
              "capture_manifest_sha256": manifest["manifest_sha256"],
              "source_status": manifest["status"], "source_http_status": manifest["http_status"], "source_reason": manifest.get("reason"),
              "price_input": "local_1218_fixture", "execution": "scripted_synthetic_profiles",
              "product_release_verified": False, "real_customers": None, "business_effect": None,
              "external_model_calls": 0, "journey": JOURNEY, "observations": [], "triage_candidates": {}}
    report["previous_report"] = None
    prior_candidates = {}
    if previous is not None:
        raw = previous.read_bytes()
        prior = json.loads(raw)
        if (prior.get("product") != report["product"] or prior.get("source_kind") != "public_alias_http"
                or prior.get("source_status") != "available" or not isinstance(prior.get("triage_candidates"), dict)):
            raise ValueError("invalid_previous_product_report")
        prior_candidates = prior["triage_candidates"]
        report["previous_report"] = {"report_sha256": hashlib.sha256(raw).hexdigest(),
                                     "release_or_content_identity": prior["release_or_content_identity"]}
    for profile, p1, p2 in zip(catalog["profiles"], first["participants"], second["participants"]):
        for task in profile["task_ids"]:
            status, response = assess(task, p1, profile["device"] == "mobile")
            repeated, second_response = assess(task, p2, profile["device"] == "mobile")
            item = {"profile_id": profile["id"], "task_id": task, "criteria": catalog["qa_only"]["acceptance_by_task"][task]["criteria"],
                    "result": status, "observed_response": response, "repeat_result": repeated,
                    "same_observation": response == second_response,
                    "artifact": original.name + "/report.json", "repeat_artifact": repeat.name + "/report.json"}
            frames = (p1["observation"] or {}).get("frames", [])
            if task == "planera_tre_timmar":
                item["criterion_scope"] = "K2:s billigaste sammanhängande tretimmarsfönster."
                item["window_evidence"] = {}
                for label, participant in (("first", p1), ("repeat", p2)):
                    captured = (participant["observation"] or {}).get("frames", [])
                    reading = captured[-1]["rendered"] if captured else {}
                    item["window_evidence"][label] = {
                        "method": reading.get("window_evidence_method"),
                        "hours": reading.get("window_hours", []),
                        "row_marking_visible": reading.get("window_marking_visible"),
                    }
            if prior_candidates:
                item["retest_of"] = [key for key, candidate in prior_candidates.items()
                                     if candidate["finding"]["task_id"] == task and candidate["finding"]["profile_id"] == profile["id"]]
            if frames:
                item["artifact"] = original.name + "/" + frames[-1]["screenshot"]
            if status == repeated == "deviation" and item["same_observation"] and manifest["source_kind"] == "public_alias_http":
                finding = {"source":"synthetic_panel", "type":"observed_functional_failure",
                           "profile_id":profile["id"], "task_id":task, "observed_response":response,
                           "release_or_content_identity":report["release_or_content_identity"],
                           "artifact_reference":item["artifact"], "recorded_at_utc":first["finished_at"],
                           "action_trace":[frame["step"] for frame in frames], "reproduction_steps":[
                               "Öppna samma sparade innehåll i en ny webbläsarprocess och upprepa den tilldelade uppgiften."], "reproduced":True}
                validate_finding(finding, catalog=catalog, artifact_root=original.parent)
                signals = frames[-1]["rendered"]
                cause = task
                if task in {"aterkomst", "saknat_morgondagspris"}:
                    cause += ":" + response
                if task == "pris_eget_omrade":
                    expected = means(fixture(CLOCK.date(), "SE2"), CLOCK.date())[18]
                    causes = []
                    if abs(signals["price_at_18"] - expected) > 0.051:
                        causes.append("fel_timpris")
                    if not signals["unit_visible"]:
                        causes.append("enhet_osynlig")
                    if profile["device"] == "mobile" and frames[-1]["viewport"]["content"] > 360:
                        causes.append("mobil_overbredd")
                    cause += ":" + ",".join(causes)
                key = hashlib.sha256(("elpriskollen:" + manifest["snapshot_sha256"] + ":" + cause).encode()).hexdigest()
                report["triage_candidates"].setdefault(key, {"finding":finding, "queue_status":"underlag_for_teknisk_bedomning",
                                                          "customer_consequence": next(t["instruction"] for t in catalog["tasks"] if t["id"] == task),
                                                          "repair_cost":None, "production_write": False})
            report["observations"].append(item)
    out.mkdir(parents=True, exist_ok=True)
    report["qa_coverage"] = qa_coverage(report["observations"])
    write_json(out / "customer-panel.json", report)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="command", required=True)
    prepare_cmd = subs.add_parser("prepare")
    prepare_cmd.add_argument("--out", type=Path, required=True)
    summary = subs.add_parser("summarize")
    for name in ("snapshot", "first", "repeat", "out"):
        summary.add_argument("--" + name, type=Path, required=True)
    summary.add_argument("--previous", type=Path, help="Föregående sparade rapport vid omprov på rättad version")
    args = parser.parse_args()
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    if args.command == "prepare":
        prepare(catalog, args.out)
    else:
        report = summarize(catalog, args.snapshot, args.first, args.repeat, args.out, previous=args.previous)
        if report["source_kind"] == "public_alias_http" and report["source_status"] == "available":
            raw = json.loads((args.first / "report.json").read_text(encoding="utf-8"))
            for entry in raw["participants"]:
                obs = entry.get("observation") or {}
                frames = obs.get("frames", [])
                frame = frames[-1] if frames else {}
                print(json.dumps({"profile_id": entry["id"], "browser_status": entry["status"], "problems": obs.get("problems"),
                                  "landmarks": frame.get("landmarks"), "aria_excerpt": frame.get("aria", "")[:400]}, ensure_ascii=False))
        for observation in report["observations"]:
            print(json.dumps({key: observation[key] for key in ("profile_id", "task_id", "result", "repeat_result", "observed_response")}, ensure_ascii=False))
        counts = {key: sum(item["result"] == key for item in report["observations"]) for key in ("observed", "deviation", "unknown")}
        print(json.dumps({"source": report["source_kind"], "http": report["source_http_status"], "status": report["source_status"],
                          "reason": report["source_reason"], "identity": report["release_or_content_identity"], "outcomes":counts,
                          "technical_candidates": len(report["triage_candidates"]), "real_customers": None}))


if __name__ == "__main__":
    main()
