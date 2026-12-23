"""Återupptagning per verifierat steg (migration 101).

Ett steg som har verifierats (agentens arbete committat, gröna tester, en
visuell granskning) sparas i zeus_stegkontroller med uppdraget, workerns
kodversion (git-commit) och en hash av stegets indata. När uppdraget körs igen
efter ett avbrott återanvänds resultatet bara om alla tre stämmer; annars körs
steget om. Databasen lämnar bara ut ett steg medan uppdraget är claimat av en
exekverare, utan nödstopp och med giltigt mandat.

Externa sidoeffekter (push, betallänk, publicering, kvitto) skyddas inte här
utan av sina egna nycklar (zeus_sidoeffekter, 042) och av databasens kvitto,
som ger samma utfall för samma commit (101). Ett återanvänt steg hoppar bara
över arbete som redan är gjort och verifierat.
"""
import hashlib
import json
import re
import subprocess
from pathlib import Path

import safety_v2

_SHA = re.compile(r"^[0-9a-f]{40}$")


class StegSparr(RuntimeError):
    """Databasen nekade (nödstopp, mandat, ingen exekverare): inget körs vidare."""


class Avbruten(RuntimeError):
    """Nödstoppet eller ägaren stoppade uppdraget mellan två steg."""


def kodversion(rot=None, run=subprocess.run):
    """Workerns git-commit, eller None (då återanvänds inget)."""
    try:
        sha = run(["git", "rev-parse", "HEAD"], cwd=str(rot or Path(__file__).resolve().parent),
                  capture_output=True, text=True, timeout=20, check=True).stdout.strip()
    except Exception:
        return None
    return sha if _SHA.match(sha) else None


def indata_hash(indata):
    return hashlib.sha256(json.dumps(indata, sort_keys=True, ensure_ascii=False, default=str)
                          .encode("utf-8")).hexdigest()


class Stegkontroll:
    def __init__(self, client, task_id, kod, abort_check=None):
        self.client = client
        self.task_id = task_id
        self.kod = kod if kod and _SHA.match(kod) else None
        self.abort_check = abort_check
        self.ateranvanda = []

    def kontrollera_avbrott(self):
        if self.abort_check and self.abort_check():
            raise Avbruten("uppdraget stoppades mellan två steg (nödstopp, lås eller ägaren)")

    def hamta(self, steg, indata):
        """Det sparade resultatet, eller None. En spärr i databasen stoppar uppdraget."""
        self.kontrollera_avbrott()
        if not self.kod:
            return None
        try:
            res = (self.client.rpc("zeus_stegkontroll_hamta", {
                "p_task": self.task_id, "p_steg": steg, "p_kodversion": self.kod,
                "p_input_hash": indata_hash(indata)}).execute()).data
        except Exception as e:
            if "zeus_spärr" in str(e):
                raise StegSparr(f"steget {steg} återupptas inte: {str(e)[:200]}") from None
            print(f"[warn] verifierat steg {steg} kunde inte läsas; steget körs: {safety_v2.fel_for_stdout(e)}")
            return None
        if isinstance(res, dict):
            self.ateranvanda.append(steg)
            return res
        return None

    def spara(self, steg, indata, resultat):
        """Best-effort: ett steg som inte kunde sparas körs bara om nästa gång."""
        if not self.kod:
            return False
        try:
            res = (self.client.rpc("zeus_stegkontroll_spara", {
                "p_task": self.task_id, "p_steg": steg, "p_kodversion": self.kod,
                "p_input_hash": indata_hash(indata), "p_resultat": resultat}).execute()).data or {}
            return bool(res.get("sparad"))
        except Exception as e:
            print(f"[warn] verifierat steg {steg} kunde inte sparas: {safety_v2.fel_for_stdout(e)}")
            return False
