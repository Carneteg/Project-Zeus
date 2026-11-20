# G2 forbidden-diff — 2026-11-20

Same-binary check: wedge + contrast against one HTTP artifact.

```json
{
  "g2": "forbidden-diff",
  "pcsVersion": "0.1",
  "atomIds": [
    "Atom.Action.Dispatch",
    "Atom.Bridge.Llm",
    "Atom.Intent.Propose",
    "Atom.Store.Durable"
  ],
  "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648",
  "probes": [
    {
      "fixtureId": "wedge-booking",
      "kind": "wedge",
      "intentStatus": 200,
      "intentKeys": [
        "llm",
        "outcome",
        "replay"
      ],
      "intentHash": "sha256:3ff31f6f57d6344cbd00a8bd51bd900ac1324862d736fae70873cc7679cc7650",
      "expectedAtoms": [
        "Atom.Intent.Propose",
        "Atom.Action.Dispatch"
      ]
    },
    {
      "fixtureId": "contrast-inventory",
      "kind": "contrast",
      "intentStatus": 200,
      "intentKeys": [
        "llm",
        "outcome",
        "replay"
      ],
      "intentHash": "sha256:3ff31f6f57d6344cbd00a8bd51bd900ac1324862d736fae70873cc7679cc7650",
      "expectedAtoms": [
        "Atom.Intent.Propose",
        "Atom.Store.Durable"
      ]
    }
  ],
  "forbidden": [],
  "exit": "ok"
}
```

Exit: **ok** (no forbidden domain forks).
