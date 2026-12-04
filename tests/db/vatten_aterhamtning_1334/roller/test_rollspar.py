"""Prova avläsaren med workerns verkliga begäran och Växelns ordinarie omformning."""
import json
import subprocess
import sys
import unittest
from unittest.mock import patch

from rollspar import REPO, las_anrop

sys.path.insert(0, str(REPO / "tests"))
from test_vaxel_klient import FakeResponse, agent, worker


def worker_request(task):
    outgoing = []
    def transport(req, timeout):
        if req.full_url != "https://edge.invalid/functions/v1/vaxel":
            raise AssertionError("Provtransporten är obunden")
        outgoing.append(json.loads(req.data))
        return FakeResponse({"content": [{"type": "text", "text": "Prov"}], "stop_reason": "end_turn"})
    client = worker.VaxelClient("https://edge.invalid", "local-only", "zeus", task["id"], "skriva", "worker", None)
    with patch.dict(agent.RUN_CONFIG, client=client), patch.object(worker.urllib.request, "urlopen", side_effect=transport):
        agent.ask_agent(task["goal"], [], {})
    return outgoing[0]


def provider_requests(request):
    # Samma omformare som index.ts använder vid leverantörsgränsen. Detta
    # avgränsade prov väljer två format och räknar aldrig ett modellutfall.
    code = """
      import {injectGovernance,toOpenAIChat} from './supabase/functions/vaxel/core.ts';
      import fs from 'node:fs';
      const r = injectGovernance(JSON.parse(fs.readFileSync(0,'utf8'))).request;
      const chat = toOpenAIChat(r, 'mistral-small-2603', 'mistral');
      if (!chat.body) throw Error(chat.orsak);
      process.stdout.write(JSON.stringify([{model:'claude-opus-5-5',...r},chat.body]));
    """
    out = subprocess.run(["node", "--input-type=module", "-e", code], input=json.dumps(request),
                         text=True, cwd=REPO, capture_output=True, check=True)
    return json.loads(out.stdout)


class Rollspar(unittest.TestCase):
    def test_roller_och_revisioner_over_bada_anropsformaten(self):
        binding = {"project_id": "projekt-1334", "order_id": "order-1334", "incident_id": "arende-1334"}
        for role in ("Zeus", "projektledaren"):
            for revision in ("a" * 40, "b" * 40):
                with self.subTest(role=role, revision=revision):
                    task = {"id": "00000000-0000-4000-8000-000000001334", "goal": f"{role}: " +
                            " ".join([*binding.values(), revision])}
                    request = worker_request(task)
                    for outer in provider_requests(request):
                        evidence = las_anrop(request, outer, task=task, revision=revision, **binding)
                        self.assertTrue(evidence["mal_framme"] and evidence["styrkontrakt_framme"])
                        self.assertTrue(all(evidence["bindningar_i_uppdraget"].values()))
                        self.assertEqual(evidence["model"], outer["model"])
                        self.assertEqual(evidence["trace_id"], request["trace_id"])
                        old = "b" * 40 if revision == "a" * 40 else "a" * 40
                        self.assertFalse(las_anrop(request, outer, task=task, revision=old,
                                                   **binding)["bindningar_i_uppdraget"]["revision"])
                        # Ett mål som bara finns i assistentens svar är inget mottagarkvitto.
                        outer = dict(outer, messages=[{"role": "assistant", "content": task["goal"]}])
                        self.assertFalse(las_anrop(request, outer, task=task, revision=revision,
                                                  **binding)["mal_framme"])


if __name__ == "__main__":
    unittest.main()
