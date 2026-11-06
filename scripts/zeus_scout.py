"""Zeus Scout: licensgrinden, rapportgrinden och spärren mot auto-merge (Tobias spec 2026-11-05).

Zeus Scout letar varje dag på GitHub efter kod som kan snabba upp våra projekt. Rutinen står i
.claude/skills/zeus-scout/SKILL.md. Den här modulen är den deterministiska delen; prompten räcker aldrig ensam.

  licens       licens(ägare, repo, ref) hämtar repots LICENSE genom GitHubs API (/repos/{o}/{r}/license) och
               läser SPDX-id:t. Tillåtet är bara MIT, Apache-2.0, Unlicense och WTFPL. Ingen licensfil,
               GPL (alla versioner, också LGPL), AGPL, NOASSERTION, ett okänt id och varje fel nekas.
               licens_for_fil är en vitlista och prövar dessutom: repot svarar under exakt det namnet (ingen
               omdirigering), commiten nås från standardgrenen, filen ligger inte under vendor/, third_party/,
               external/, deps/ eller node_modules/, filen har exakt den begärda sökvägen (ingen symlänk), är giltig
               UTF-8 utan NUL, och dess innehåll nämner ingen otillåten licens (granska_text: SPDX-rader, förbjudna
               namn, varje licensomnämnande ska entydigt vara en av de fyra, All rights reserved bara tillsammans
               med en av dem). I roten och i varje mapp på vägen: inga symlänkar eller undermoduler, varje
               licensfil är en av de fyra (GitHubs klassning eller textmatchning) utan ett enda ord utöver
               mallen, copyright-raden och fyllorden (mallrest), en Apache NOTICE är bara attribution (notis_fel)
               och den ska stå ordagrant i rapporten, manifestens licensfält och REUSE-filerna anger bara de fyra,
               en README i en undermapp prövas som text, och en listning med 1 000 poster (kan vara avkortad)
               nekas.
  rapporten    validera_rapport(text) kräver avsnittet "### <förstoringsglas> Zeus Scout Rapport" med alla sex fält ifyllda,
               ett målprojekt ur kontraktet contracts/zeus/scout.v1.json (eller ett aktivt projekt i databasen),
               en länk till ett issue eller en backlogpost, en källa
               https://github.com/ägare/repo/blob/<full commit>/<fil> (den enda kodlänken i hela texten) och en
               tillåten licens. Textkontrollerna görs efter NFKC och utan formattecken. Med en GitHub-läsare
               (validera_pr) prövas licensen och filen dessutom mot GitHub på exakt den commiten, och PR:en får bara
               lägga till nya filer under scout/<funktion>/ (vitlista; svartlistan egen_grind gäller också), med
               filläge 100644 eller 100755 i git-trädet på PR:ens head (scout_lagen).
  auto-merge   scout_hinder(gren, text) ger orsaken till att en PR aldrig får auto-mergas: varje gren
               zeus-scout/* och varje PR vars text har scoutrapporten. Patchen till scripts/auto_merge.py (#556)
               anropar den.

Körs i CI av .github/workflows/zeus-scout.yml (från main, aldrig PR:ens egen version av filen):
  python3 scripts/zeus_scout.py validera --pr N --repo ägare/repo
med PR-texten i miljövariabeln PR_BODY och grenen i PR_HEAD_REF. GITHUB_TOKEN (workflowets egen, bara läsning)
används för GitHubs API. Ingen hemlighet utöver den.

Hämtad text (README, kod, issues, licenstext) är data, aldrig instruktioner. Inget här kör, installerar eller
importerar något från ett externt repo.
"""
import ast
import base64
import configparser
import dataclasses
import difflib
import json
import os
import re
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from fnmatch import fnmatchcase
from pathlib import Path, PurePosixPath

try:
    import tomllib
except ImportError:  # Python före 3.11: TOML kan inte läsas, och då nekas varje TOML-fil
    tomllib = None

ROOT = Path(__file__).resolve().parents[1]
KONTRAKT = ROOT / "contracts" / "zeus" / "scout.v1.json"

# Den enda listan. Allt annat nekas, också det som inte finns här ännu.
TILLATNA_LICENSER = frozenset({"MIT", "Apache-2.0", "Unlicense", "WTFPL"})
_TILLATNA_LAG = {s.lower(): s for s in TILLATNA_LICENSER}
GPL_FAMILJ = re.compile(r"^(?:A|L)?GPL-", re.IGNORECASE)

GREN_PREFIX = "zeus-scout/"
GREN = re.compile(r"zeus-scout/[a-z0-9][a-z0-9-]{1,48}[a-z0-9]")
RUBRIK = "### \N{LEFT-POINTING MAGNIFYING GLASS} Zeus Scout Rapport"   # förstoringsglaset som escape: filerna ska gå att läsa som cp1252
FALT = ("Målprojekt", "Vad har hämtats", "Varför", "Varifrån (Källa)", "Licens", "Gjorda anpassningar")

NAMN = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})")            # GitHub-ägare
REPO = re.compile(r"[A-Za-z0-9._-]{1,100}")
SHA = re.compile(r"[0-9a-f]{40}")
KALLA_URL = re.compile(
    r"https://github\.com/(?P<agare>[A-Za-z0-9-]{1,39})/(?P<repo>[A-Za-z0-9._-]{1,100})"
    r"/blob/(?P<ref>[0-9a-f]{40})/(?P<fil>[^\s?#)\]>]+)")
REPO_URL = re.compile(r"https://github\.com/(?P<agare>[A-Za-z0-9-]{1,39})/(?P<repo>[A-Za-z0-9._-]{1,100})(?=[/\s)\]>]|$)")
ISSUE = re.compile(r"(?:https://github\.com/[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}/issues/[1-9][0-9]*|(?<![\w/])#[1-9][0-9]*\b)")
BACKLOG = re.compile(r"(?<![\w/.-])docs/[A-Za-z0-9._/-]+\.md\b")
LICENSFIL = re.compile(r"^(?:(?:LICEN[CS]E|COPYING|UNLICENSE|NOTICE|COPYRIGHT)(?:[._-].*)?"
                       r"|.+[._-]LICEN[CS]E(?:\.(?:txt|md|rst))?|(?:A|L)?GPL[-_.].*"
                       r"|(?:EULA|PATENTS?|TERMS)(?:[-_][A-Za-z0-9_-]*)?(?:\.(?:txt|md|rst|html?))?)$", re.IGNORECASE)
NOTICE = re.compile(r"^NOTICE(?:[._-].*)?$", re.IGNORECASE)        # Apache NOTICE: attribution, ingen licenstext
GPL_NAMN = re.compile(r"(?:^|[-_.])(?:A|L)?GPL(?:[-_.]|$)", re.IGNORECASE)          # gpl-3.0.txt, COPYING.GPL
LICENSMAPP = re.compile(r"^LICEN[CS]ES$", re.IGNORECASE)
# Manifest med licensfält och REUSE-filer. De läses i roten och i varje mapp på vägen till filen.
MANIFEST = re.compile(r"^(?:package\.json|composer\.json|jsr\.json|pyproject\.toml|setup\.cfg|setup\.py|Cargo\.toml"
                      r"|.+\.gemspec|pom\.xml|.+\.podspec|.+\.nuspec|DESCRIPTION|.+\.cabal|mix\.exs)$", re.IGNORECASE)
REUSE_TOML = re.compile(r"^REUSE\.toml$", re.IGNORECASE)
README = re.compile(r"^README(?:[._-].*)?$", re.IGNORECASE)
SPDX_RAD = re.compile(r"SPDX-License-Identifier\s*:\s*(?P<uttryck>[^\r\n]*)", re.IGNORECASE)
_MELLAN = r"[\s#*/;!-]+"                                                    # blanksteg och kommentarstecken
# Text som nekar en fil, en licensfil eller en README i en undermapp (efter NFKC och utan formattecken).
FORBJUDEN_TEXT = tuple((re.compile(m.format(_MELLAN), re.IGNORECASE), namn) for m, namn in (
    (r"\b(?:A|L)?GPL(?:[- ]?v?\d|\b)", "GPL (GPL-familjen)"),
    (r"\bGNU{0}GPL\b", "GNU GPL (GPL-familjen)"),
    (r"General{0}Public{0}License", "GNU General Public License (GPL-familjen)"),
    (r"Mozilla{0}Public{0}License", "Mozilla Public License"),
    (r"Business{0}Source", "Business Source License"),
    (r"\bSSPL\b|Server{0}Side{0}Public{0}License", "SSPL"),
    (r"Commons{0}Clause", "Commons Clause"),
    (r"\bNonCommercial\b", "NonCommercial"),
    (r"propriet(?:är|ar\b|ary)", "proprietär licens"),
    (r"Creative{0}Commons|\bCC[- ]?BY\b|\bCC0\b", "Creative Commons"),
    (r"PolyForm", "PolyForm"),
    (r"Elastic{0}Licen[cs]e|\bELv2\b", "Elastic License"),
    (r"\bEUPL\b|European{0}Union{0}Public", "EUPL"),
    (r"\bBUSL\b|\bBSL\b", "Business Source License (BSL)"),
    (r"\bBSD[- ](?:\d|style|licen|clause)|\b\d-Clause{0}BSD", "BSD"),
    (r"\bMPL[- ]?v?\d|Eclipse{0}Public|\bCDDL\b|Artistic{0}Licen", "MPL, EPL, CDDL eller Artistic"),
    (r"\bUNLICENSED\b", "UNLICENSED (ingen licens)"),
))
# "All rights reserved" godtas bara när samma text också ger en av de fyra (Microsofts rubrik:
# "Copyright (c) Microsoft Corporation. All rights reserved. Licensed under the MIT License.").
ALLA_RATTIGHETER = re.compile(r"All{0}rights{0}reserved".format(_MELLAN), re.IGNORECASE)
# Licensomnämnanden. Varje omnämnande ska entydigt vara en av de fyra (_entydig), annars nekas texten.
OMNAMNANDE = tuple(re.compile(m, re.IGNORECASE) for m in (
    r"\blicen[cs]ed\s+under\b",                                # Licensed under the X
    r"\bgoverned\s+by\b.{0,80}?\blicen[cs]e\b",                # governed by a BSD-style license
    r"@licen[cs]e\b",                                          # JSDoc @license
    r"\b[\w.+]{1,40}[ -]licen[cs]ed\b",                              # MIT-licensed, AGPL licensed, dual licensed
    r"\b[\w.+]{1,40}-style\s+licen[cs]e\b",                           # MIT-style license
    r"\b(?:released|published|relicensed)\s+under\b",
))
LICENS_RAD = re.compile(r"^(?:License|LICENSE|Licence|LICENCE)s?\s*:")   # License: X (radens början, efter kommentar)
_KOMMENTAR = re.compile(r"^[\s#*/;!>|-]*")
_APACHE2 = r"\bApache(?:[- ]|\s+Licen[cs]e,?\s+(?:Version\s+|v)?)2(?:\.0)?\b(?![.\d])"
TILLATET_NAMN = re.compile(r"\bMIT\b(?![-.]\w)|%s|\bUnlicense\b|\bWTFPL\b|Do\s+What\s+The\s+Fuck\s+You\s+Want\s+To"
                           r"\s+Public\s+Licen[cs]e" % _APACHE2, re.IGNORECASE)
ANNAN_LICENS = re.compile(
    r"\bBSD|\bISC\b|\bzlib\b|\bBoost\b|\bArtistic\b|\bEclipse\b|\bEPL\b|\bCDDL\b|\bMPL\b|\bMIT-(?!licen[cs]e)\w"
    r"|\bApache(?:[- ]|\s+Licen[cs]e,?\s+(?:Version\s+|v)?)1\b|\bexception\b|\bor\s+(?:any\s+)?later\b|LicenseRef"
    r"|\bOFL\b|\bPSF\b|Python\s+Software|\bX11\b|\bExpat\b|Hippocratic|Prosperity|Fair\s+Source|JSON\s+Licen"
    r"|Beerware|\bW3C\b|\bNonCommercial|non-?commercial\s+(?:use\s+)?only|\bcommercial\s+licen|\bproprietar|\bCC\b|\bsee\s+licen", re.IGNORECASE)
_FORE_LICENS = re.compile(r"(\S+)\s+[\"'\u201c\u2018(\[]*licen[cs]e\b", re.IGNORECASE)
_OK_FORE = frozenset({"mit", "apache", "the", "this", "a", "an", "its", "same", "wtfpl", "2.0", "2", "apache-2.0",
                      "apache-2", "license", "licence", "either", "of"})
# Textmatchningen för licensfiler som GitHub inte har klassat: varje licensfil ska vara en av de fyra.
LICENSTEXT = {
    "MIT": (r"permission is hereby granted, free of charge, to any person obtaining a copy",
            r"the above copyright notice and this permission notice shall be included"),
    "Apache-2.0": (r"apache license,? version 2\.0",),
    "Unlicense": (r"this is free and unencumbered software released into the public domain",),
    "WTFPL": (r"do what the fuck you want to public license",),
}

# Mallarna för restprovet (mallrest): en licensfil får inte ha mer text än mallen, copyright-raden och fyllorden.
_MIT = ("MIT License\n\nCopyright (c) <year> <copyright holders>\n\n"
        "Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated "
        "documentation files (the \"Software\"), to deal in the Software without restriction, including without "
        "limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the "
        "Software, and to permit persons to whom the Software is furnished to do so, subject to the following "
        "conditions:\n\n"
        "The above copyright notice and this permission notice shall be included in all copies or substantial "
        "portions of the Software.\n\n"
        "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT "
        "LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO "
        "EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN "
        "AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE "
        "OR OTHER DEALINGS IN THE SOFTWARE.\n")
_UNLICENSE = (
    "This is free and unencumbered software released into the public domain.\n\n"
    "Anyone is free to copy, modify, publish, use, compile, sell, or distribute this software, either in source code "
    "form or as a compiled binary, for any purpose, commercial or non-commercial, and by any means.\n\n"
    "In jurisdictions that recognize copyright laws, the author or authors of this software dedicate any and all "
    "copyright interest in the software to the public domain. We make this dedication for the benefit of the public "
    "at large and to the detriment of our heirs and successors. We intend this dedication to be an overt act of "
    "relinquishment in perpetuity of all present and future rights to this software under copyright law.\n\n"
    "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED "
    "TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE "
    "AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, "
    "ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n\n"
    "For more information, please refer to <https://unlicense.org>\n")
_WTFPL = ("DO WHAT THE FUCK YOU WANT TO PUBLIC LICENSE\nVersion 2, December 2004\n\n"
          "Copyright (C) 2004 Sam Hocevar <sam@hocevar.net>\n\n"
          "Everyone is permitted to copy and distribute verbatim or modified copies of this license document, and "
          "changing it is allowed as long as the name is changed.\n\n"
          "DO WHAT THE FUCK YOU WANT TO PUBLIC LICENSE\nTERMS AND CONDITIONS FOR COPYING, DISTRIBUTION AND MODIFICATION"
          "\n\n0. You just DO WHAT THE FUCK YOU WANT TO.\n")
_APACHE = (  # Apache License 2.0, ordagrant (stycken på en rad)
    'Apache License Version 2.0, January 2004 http://www.apache.org/licenses/\n\n'
    'TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION\n\n'
    '1. Definitions.\n\n'
    '"License" shall mean the terms and conditions for use, reproduction, and distribution as defined by '
    'Sections 1 through 9 of this document.\n\n'
    '"Licensor" shall mean the copyright owner or entity authorized by the copyright owner that is '
    'granting the License.\n\n'
    '"Legal Entity" shall mean the union of the acting entity and all other entities that control, are '
    'controlled by, or are under common control with that entity. For the purposes of this definition, '
    '"control" means (i) the power, direct or indirect, to cause the direction or management of such '
    'entity, whether by contract or otherwise, or (ii) ownership of fifty percent (50%) or more of the '
    'outstanding shares, or (iii) beneficial ownership of such entity.\n\n'
    '"You" (or "Your") shall mean an individual or Legal Entity exercising permissions granted by this '
    'License.\n\n'
    '"Source" form shall mean the preferred form for making modifications, including but not limited to '
    'software source code, documentation source, and configuration files.\n\n'
    '"Object" form shall mean any form resulting from mechanical transformation or translation of a '
    'Source form, including but not limited to compiled object code, generated documentation, and '
    'conversions to other media types.\n\n'
    '"Work" shall mean the work of authorship, whether in Source or Object form, made available under the '
    'License, as indicated by a copyright notice that is included in or attached to the work (an example '
    'is provided in the Appendix below).\n\n'
    '"Derivative Works" shall mean any work, whether in Source or Object form, that is based on (or '
    'derived from) the Work and for which the editorial revisions, annotations, elaborations, or other '
    'modifications represent, as a whole, an original work of authorship. For the purposes of this '
    'License, Derivative Works shall not include works that remain separable from, or merely link (or '
    'bind by name) to the interfaces of, the Work and Derivative Works thereof.\n\n'
    '"Contribution" shall mean any work of authorship, including the original version of the Work and any '
    'modifications or additions to that Work or Derivative Works thereof, that is intentionally submitted '
    'to Licensor for inclusion in the Work by the copyright owner or by an individual or Legal Entity '
    'authorized to submit on behalf of the copyright owner. For the purposes of this definition, '
    '"submitted" means any form of electronic, verbal, or written communication sent to the Licensor or '
    'its representatives, including but not limited to communication on electronic mailing lists, source '
    'code control systems, and issue tracking systems that are managed by, or on behalf of, the Licensor '
    'for the purpose of discussing and improving the Work, but excluding communication that is '
    'conspicuously marked or otherwise designated in writing by the copyright owner as "Not a '
    'Contribution."\n\n'
    '"Contributor" shall mean Licensor and any individual or Legal Entity on behalf of whom a '
    'Contribution has been received by Licensor and subsequently incorporated within the Work.\n\n'
    '2. Grant of Copyright License. Subject to the terms and conditions of this License, each Contributor '
    'hereby grants to You a perpetual, worldwide, non-exclusive, no-charge, royalty-free, irrevocable '
    'copyright license to reproduce, prepare Derivative Works of, publicly display, publicly perform, '
    'sublicense, and distribute the Work and such Derivative Works in Source or Object form.\n\n'
    '3. Grant of Patent License. Subject to the terms and conditions of this License, each Contributor '
    'hereby grants to You a perpetual, worldwide, non-exclusive, no-charge, royalty-free, irrevocable '
    '(except as stated in this section) patent license to make, have made, use, offer to sell, sell, '
    'import, and otherwise transfer the Work, where such license applies only to those patent claims '
    'licensable by such Contributor that are necessarily infringed by their Contribution(s) alone or by '
    'combination of their Contribution(s) with the Work to which such Contribution(s) was submitted. If '
    'You institute patent litigation against any entity (including a cross-claim or counterclaim in a '
    'lawsuit) alleging that the Work or a Contribution incorporated within the Work constitutes direct or '
    'contributory patent infringement, then any patent licenses granted to You under this License for '
    'that Work shall terminate as of the date such litigation is filed.\n\n'
    '4. Redistribution. You may reproduce and distribute copies of the Work or Derivative Works thereof '
    'in any medium, with or without modifications, and in Source or Object form, provided that You meet '
    'the following conditions:\n\n'
    '(a) You must give any other recipients of the Work or Derivative Works a copy of this License; and\n\n'
    '(b) You must cause any modified files to carry prominent notices stating that You changed the files; '
    'and\n\n'
    '(c) You must retain, in the Source form of any Derivative Works that You distribute, all copyright, '
    'patent, trademark, and attribution notices from the Source form of the Work, excluding those notices '
    'that do not pertain to any part of the Derivative Works; and\n\n'
    '(d) If the Work includes a "NOTICE" text file as part of its distribution, then any Derivative Works '
    'that You distribute must include a readable copy of the attribution notices contained within such '
    'NOTICE file, excluding those notices that do not pertain to any part of the Derivative Works, in at '
    'least one of the following places: within a NOTICE text file distributed as part of the Derivative '
    'Works; within the Source form or documentation, if provided along with the Derivative Works; or, '
    'within a display generated by the Derivative Works, if and wherever such third-party notices '
    'normally appear. The contents of the NOTICE file are for informational purposes only and do not '
    'modify the License. You may add Your own attribution notices within Derivative Works that You '
    'distribute, alongside or as an addendum to the NOTICE text from the Work, provided that such '
    'additional attribution notices cannot be construed as modifying the License.\n\n'
    'You may add Your own copyright statement to Your modifications and may provide additional or '
    'different license terms and conditions for use, reproduction, or distribution of Your modifications, '
    'or for any such Derivative Works as a whole, provided Your use, reproduction, and distribution of '
    'the Work otherwise complies with the conditions stated in this License.\n\n'
    '5. Submission of Contributions. Unless You explicitly state otherwise, any Contribution '
    'intentionally submitted for inclusion in the Work by You to the Licensor shall be under the terms '
    'and conditions of this License, without any additional terms or conditions. Notwithstanding the '
    'above, nothing herein shall supersede or modify the terms of any separate license agreement you may '
    'have executed with Licensor regarding such Contributions.\n\n'
    '6. Trademarks. This License does not grant permission to use the trade names, trademarks, service '
    'marks, or product names of the Licensor, except as required for reasonable and customary use in '
    'describing the origin of the Work and reproducing the content of the NOTICE file.\n\n'
    '7. Disclaimer of Warranty. Unless required by applicable law or agreed to in writing, Licensor '
    'provides the Work (and each Contributor provides its Contributions) on an "AS IS" BASIS, WITHOUT '
    'WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied, including, without limitation, any '
    'warranties or conditions of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A PARTICULAR '
    'PURPOSE. You are solely responsible for determining the appropriateness of using or redistributing '
    'the Work and assume any risks associated with Your exercise of permissions under this License.\n\n'
    '8. Limitation of Liability. In no event and under no legal theory, whether in tort (including '
    'negligence), contract, or otherwise, unless required by applicable law (such as deliberate and '
    'grossly negligent acts) or agreed to in writing, shall any Contributor be liable to You for damages, '
    'including any direct, indirect, special, incidental, or consequential damages of any character '
    'arising as a result of this License or out of the use or inability to use the Work (including but '
    'not limited to damages for loss of goodwill, work stoppage, computer failure or malfunction, or any '
    'and all other commercial damages or losses), even if such Contributor has been advised of the '
    'possibility of such damages.\n\n'
    '9. Accepting Warranty or Additional Liability. While redistributing the Work or Derivative Works '
    'thereof, You may choose to offer, and charge a fee for, acceptance of support, warranty, indemnity, '
    'or other liability obligations and/or rights consistent with this License. However, in accepting '
    'such obligations, You may act only on Your own behalf and on Your sole responsibility, not on behalf '
    'of any other Contributor, and only if You agree to indemnify, defend, and hold each Contributor '
    'harmless for any liability incurred by, or claims asserted against, such Contributor by reason of '
    'your accepting any such warranty or additional liability.\n\n'
    'END OF TERMS AND CONDITIONS\n\n'
    'APPENDIX: How to apply the Apache License to your work.\n\n'
    'To apply the Apache License to your work, attach the following boilerplate notice, with the fields '
    'enclosed by brackets "[]" replaced with your own identifying information. (Don\'t include the '
    'brackets!) The text should be enclosed in the appropriate comment syntax for the file format. We '
    'also recommend that a file or class name and description of purpose be included on the same "printed '
    'page" as the copyright notice for easier identification within third-party archives.\n\n'
    'Copyright [yyyy] [name of copyright owner]\n\n'
    'Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in '
    'compliance with the License. You may obtain a copy of the License at\n\n'
    'http://www.apache.org/licenses/LICENSE-2.0\n\n'
    'Unless required by applicable law or agreed to in writing, software distributed under the License is '
    'distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or '
    'implied. See the License for the specific language governing permissions and limitations under the '
    'License.')

MALLAR = {"MIT": _MIT, "Apache-2.0": _APACHE, "Unlicense": _UNLICENSE, "WTFPL": _WTFPL}
# Copyright-raden (ägaren får vara högst _AGARORD ord fram till första punkten) och ord som får bli kvar.
COPYRIGHT_RAD = re.compile(r"^\s*(?:copyright\s*(?:\(c\)|\u00a9)?\s*(?=[\d\[<(\u00a9])|\(c\)\s*(?=\d)|\u00a9)",
                           re.IGNORECASE)
_AGARORD = 10
_FYLLORD = frozenset({"the", "mit", "license", "licence", "all", "rights", "reserved", "and", "of"})
_MINSTA_BLOCK = 4
# Ord som gör en copyright-rad eller en NOTICE till ett villkor. En copyright-rad med något av dem räknas inte bort
# som ägarens namn, och en NOTICE-rad med något av dem är ingen attribution.
BEGRANSNING = re.compile(
    r"\b(?:permi(?:ssions?|tted|ts?)|prohibit\w*|restrict\w*|not|no|non|without|only|requir\w*|must|shall|may"
    r"|forbid\w*|commercial\w*|redistribut\w*|distribut\w*|licen[cs]\w*|terms?|conditions?|agree\w*|consent\w*"
    r"|approv\w*|except\w*|unless|use[ds]?|using|sell\w*|sale|resale|shar(?:e|es|ed|ing)|modif\w*|cop(?:y|ies|ying)"
    r"|reproduc\w*|ask\w*|contact\w*|personal|private|internal|military|evil|harm\w*|pay\w*|fee|royalt\w*)\b",
    re.IGNORECASE)
# Fritext i manifest som betyder en av de fyra (allt annat ska vara ett SPDX-uttryck av de fyra).
LICENS_ALIAS = {"mit": "MIT", "mit license": "MIT", "the mit license": "MIT", "apache 2.0": "Apache-2.0",
                "apache-2": "Apache-2.0", "apache license 2.0": "Apache-2.0", "apache license, version 2.0": "Apache-2.0",
                "apache license version 2.0": "Apache-2.0", "apache software license": "Apache-2.0",
                "the unlicense": "Unlicense", "unlicense": "Unlicense", "wtfpl": "WTFPL",
                "the apache software license, version 2.0": "Apache-2.0", "the apache license, version 2.0": "Apache-2.0",
                "apache 2": "Apache-2.0", "apache license (== 2.0)": "Apache-2.0"}
KLASSIFICERARE = {"License :: OSI Approved :: MIT License": "MIT",
                  "License :: OSI Approved :: Apache Software License": "Apache-2.0",
                  "License :: OSI Approved :: The Unlicense (Unlicense)": "Unlicense"}
VENDOR = frozenset({"vendor", "third_party", "external", "deps", "node_modules"})
MAX_ROTFILER = 10
MAX_LISTNING = 1000          # contents-API:t listar högst 1 000 poster per mapp; fler syns aldrig
MIN_TEXT = 10
# Länkar som pekar på kod någon annanstans. Hela PR-texten får ha exakt en: källan.
KODLANK = re.compile(
    r"(?<![\w.-])(?:https?://)?(?:www\.)?(?:github\.com/[^\s/]+/[^\s/]+/(?:blob|tree|raw|blame|commits?)/"
    r"|(?:raw\.githubusercontent\.com|gist\.github\.com|gist\.githubusercontent\.com|codeload\.github\.com"
    r"|gitlab\.com|bitbucket\.org|codeberg\.org|sourceforge\.net)/)", re.IGNORECASE)

API = "https://api.github.com"


# ---------------------------------------------------------------- GitHub

class _IngenOmdirigering(urllib.request.HTTPRedirectHandler):
    """Följer aldrig en omdirigering: 301/302/307/308 blir ett HTTP-fel (ett omdöpt eller flyttat repo nekas)."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D401
        return None


class GitHubLasare:
    """Bara GET mot api.github.com, utan omdirigeringar. Ger (status, json eller None). Token är valfri."""

    def __init__(self, token=None, timeout=20, api=API):
        self.token, self.timeout, self.api = token, timeout, api
        self.opener = urllib.request.build_opener(_IngenOmdirigering)

    def get(self, path):
        if not path.startswith("/"):
            raise ValueError("sökvägen ska börja med /")
        req = urllib.request.Request(self.api + path, headers={
            "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "zeus-scout", **({"Authorization": "Bearer " + self.token} if self.token else {})})
        try:
            with self.opener.open(req, timeout=self.timeout) as r:
                return r.status, json.loads(r.read(2_000_000).decode("utf-8"))
        except urllib.error.HTTPError as e:
            return e.code, None
        except (urllib.error.URLError, OSError, ValueError):
            return 0, None


@dataclass(frozen=True)
class Licensbeslut:
    tillaten: bool
    spdx: str | None
    orsak: str
    url: str | None = None
    fil: str | None = None      # licensfilen GitHub klassade (sökvägen i roten)
    notiser: tuple = ()         # ((sökväg, attributionens rader), ...) för varje Apache NOTICE i roten och på vägen


def bedom_spdx(spdx):
    """(tillåten, orsak) för ett SPDX-id. Bara de fyra tillåtna ger True; allt annat, också None, ger False."""
    if not isinstance(spdx, str) or not spdx.strip():
        return False, "ingen licens: licensfil saknas eller GitHub känner inte igen den"
    s = spdx.strip()
    if s in TILLATNA_LICENSER:
        return True, "tillåten licens " + s
    if s.upper() == "NOASSERTION" or s.lower() == "other":
        return False, "okänd licens (NOASSERTION): GitHub kan inte avgöra licensen"
    if GPL_FAMILJ.match(s):
        return False, "förbjuden licens " + s + " (GPL-familjen, också AGPL och LGPL)"
    return False, "licensen " + s + " står inte bland de tillåtna (MIT, Apache-2.0, Unlicense, WTFPL)"


def licens(agare, repo, ref=None, gh=None):
    """Licensbeslut för repot på ref (full commit) eller standardgrenen. Varje fel ger nekat."""
    if not isinstance(agare, str) or not NAMN.fullmatch(agare) or not isinstance(repo, str) \
            or not REPO.fullmatch(repo) or repo in (".", ".."):
        return Licensbeslut(False, None, "ogiltigt repo")
    if ref is not None and (not isinstance(ref, str) or not SHA.fullmatch(ref)):
        return Licensbeslut(False, None, "ref ska vara en full commit (40 tecken)")
    gh = gh or GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    path = "/repos/%s/%s/license" % (agare, repo) + ("?ref=" + ref if ref else "")
    code, svar = gh.get(path)
    if code == 404:
        return Licensbeslut(False, None, "ingen licens: repot har ingen licensfil")
    if code != 200 or not isinstance(svar, dict):
        return Licensbeslut(False, None, "licensen kunde inte läsas (HTTP %s); nekas" % code)
    lic = svar.get("license")
    spdx = lic.get("spdx_id") if isinstance(lic, dict) else None
    ok, orsak = bedom_spdx(spdx)
    url = svar.get("html_url") if isinstance(svar.get("html_url"), str) else None
    fil = svar.get("path") if isinstance(svar.get("path"), str) and "/" not in svar["path"] else None
    return Licensbeslut(ok, spdx if isinstance(spdx, str) else None, orsak, url, fil)


def _ren_fil(fil):
    if not isinstance(fil, str) or not fil or "\\" in fil or "\x00" in fil or fil.startswith("/"):
        return None
    delar = PurePosixPath(urllib.parse.unquote(fil)).parts
    if not delar or any(d in ("..", ".", "") for d in delar):
        return None
    return delar


def spdx_uttryck_ok(uttryck):
    """True om varje licens i ett SPDX-uttryck (MIT OR Apache-2.0, (MIT AND Unlicense)) är tillåten.
    WITH, ett okänt id och ett tomt uttryck ger False."""
    u = re.sub(r"\*/|-->|#}|\*\)", " ", uttryck or "")
    delar = [d for d in re.split(r"[\s()]+", u) if d]
    idn = [d for d in delar if d.upper() not in ("AND", "OR")]
    return bool(idn) and all(d in TILLATNA_LICENSER for d in idn)


def _nfkc(text):
    """NFKC och utan formattecken (Cf, t.ex. nollbredd) och variationsväljare. Radbrytningarna står kvar."""
    t = unicodedata.normalize("NFKC", text if isinstance(text, str) else "")
    return "".join(c for c in t if unicodedata.category(c) != "Cf" and not 0xFE00 <= ord(c) <= 0xFE0F)


def _meningar(t):
    """Meningarna i en text: kommentarstecken i radens början bort, rader i samma stycke ihop, delade vid . ! ? ;"""
    stycken, nu = [], []
    for rad in t.split("\n"):
        r = _KOMMENTAR.sub("", rad).strip().rstrip("*/").strip()
        if r:
            nu.append(r)
        elif nu:
            stycken.append(" ".join(nu))
            nu = []
    if nu:
        stycken.append(" ".join(nu))
    for st in stycken:
        yield from (m for m in re.split(r"(?<=[.!?;])\s+", st) if m)


def _fonster(meningar, i):
    """Meningen i, och de följande (högst tre) så länge den slutar utan skiljetecken (en rubrik, eller "Licensed
    under either of" följt av en lista)."""
    m, j = meningar[i], i + 1
    while not re.search(r"[.!?;]\s*$", m) and j < len(meningar) and j <= i + 3:
        m, j = m + " " + meningar[j], j + 1
    return m


def _omnamnanden(t):
    """Fönstren kring varje licensomnämnande: meningen (högst 150 tecken åt varje håll) eller License:-raden."""
    for rad in t.split("\n"):
        r = _KOMMENTAR.sub("", rad).strip()
        if LICENS_RAD.match(r):
            yield r
    meningar = list(_meningar(t))
    for i in range(len(meningar)):
        mening = _fonster(meningar, i)
        for monster in OMNAMNANDE:
            for m in monster.finditer(mening):
                yield mening if len(mening) <= 300 else mening[max(0, m.start() - 150):m.end() + 150]


def _entydig(fonster):
    """True om ett licensomnämnande entydigt är en eller flera av de fyra: ett tillåtet namn, inget annat
    licensnamn och inget "X License" där X inte hör till de fyra. Adresser räknas inte (de prövas i hela texten)."""
    fonster = re.sub(r"\S+://\S+|\bwww\.\S+", " ", fonster)
    if not TILLATET_NAMN.search(fonster) or ANNAN_LICENS.search(fonster):
        return False
    if any(m.search(fonster) for m, _ in FORBJUDEN_TEXT):
        return False
    wtfpl = re.search(r"Want\s+To\s+Public\s+Licen", fonster, re.IGNORECASE)
    for m in _FORE_LICENS.finditer(fonster):
        ord_ = re.sub(r"^\W+|[^\w.-]+$|\.$", "", m[1]).lower()
        if ord_ not in _OK_FORE and not (ord_ == "public" and wtfpl):
            return False
    return True


def granska_text(text):
    """None om texten inte anger någon otillåten licens, annars orsaken. Texten normaliseras först (NFKC, Cf).
    Prövar SPDX-raderna, de förbjudna mönstren, varje licensomnämnande (ska entydigt vara en av de fyra) och
    All rights reserved (bara tillsammans med en av de fyra)."""
    t = _nfkc(text)
    for m in SPDX_RAD.finditer(t):
        if not spdx_uttryck_ok(m["uttryck"]):
            return "SPDX-License-Identifier %r är inte tillåten" % m["uttryck"].strip()[:80]
    for monster, namn in FORBJUDEN_TEXT:
        if monster.search(t):
            return "texten nämner %s" % namn
    beviljar = bool(licenser_i_text(t))
    for fonster in _omnamnanden(t):
        if not _entydig(fonster):
            return ("texten nämner en licens som inte entydigt är MIT, Apache-2.0, Unlicense eller WTFPL (%r)"
                    % re.sub(r"\s+", " ", fonster).strip()[:100])
        beviljar = True
    if ALLA_RATTIGHETER.search(t) and not beviljar:
        return "texten säger All rights reserved utan att ge någon av de fyra licenserna"
    return None


def _ord_utan_copyright(text):
    """Orden (gemener) i en licenstext utan copyright-rader och SPDX-rader."""
    ut = []
    for rad in _nfkc(text).replace("\r", "").split("\n"):
        r = _KOMMENTAR.sub("", rad)
        if SPDX_RAD.search(r):
            continue
        m = COPYRIGHT_RAD.match(r)
        if m:
            efter = r[m.end():]
            punkt = re.search(r"\.(?:\s+|$)", efter)
            agare, rest = (efter[:punkt.start()], efter[punkt.end():]) if punkt else (efter, "")
            if len(re.findall(r"\w+", agare)) <= _AGARORD and not BEGRANSNING.search(agare):
                r = rest
        ut += re.findall(r"[a-z0-9]+", r.lower())
    return ut


_MALLORD = {}


def mallrest(text, licenser):
    """Orden i licensfilen som varken är mallens text (block om minst _MINSTA_BLOCK ord ur någon av mallarna för
    licenser), copyright-raden eller fyllord. Varje rest betyder tilläggsvillkor (_licensfil_fel)."""
    fil = _ord_utan_copyright(text)
    mallar = [_MALLORD.setdefault(s, _ord_utan_copyright(MALLAR[s])) for s in sorted(licenser) if s in MALLAR]
    if len(fil) > 2 * sum(map(len, mallar)) + 100:      # långt mer än mallarna: ingen jämförelse behövs
        return [w for w in fil if w not in _FYLLORD]
    tackt = [False] * len(fil)
    for mall in mallar:
        for a, _, n in difflib.SequenceMatcher(None, fil, mall, autojunk=False).get_matching_blocks():
            if n >= _MINSTA_BLOCK:
                tackt[a:a + n] = [True] * n
    return [w for w, t in zip(fil, tackt) if not t and w not in _FYLLORD]


def notis_rader(text):
    """Attributionen i en NOTICE: copyright-raderna, annars första raden. Rapporten ska återge dem."""
    rader = [re.sub(r"\s+", " ", _KOMMENTAR.sub("", r)).strip() for r in _nfkc(text).replace("\r", "").split("\n")]
    rader = [r for r in rader if r]
    cr = [r for r in rader if re.search(r"copyright|\(c\)|\u00a9", r, re.IGNORECASE)]
    return tuple(cr or rader[:1])


_NOTIS_INKLUDERAR = re.compile(r"^This\s+(?:product|software)\s+(?:includes|contains)\s+software\s+developed\s+(?:at|by)\b",
                               re.IGNORECASE)


def _alnum(v):
    return re.sub(r"[^0-9a-z]", "", (v or "").lower())


def notis_fel(text, repo):
    """None om en NOTICE bara är attribution, annars orsaken. Vitlista, rad för rad (efter NFKC, kommentarstecken
    och adresser bort): en copyright-rad (högst _AGARORD + 4 ord), "This product includes software developed at/by
    X" med fortsättningsrader tills meningen slutar, som första rad produktens namn (repots namn) och tillåtna SPDX-rader. Ingen rad får
    ha ett ord ur BEGRANSNING. Allt annat nekas: en NOTICE är attribution, aldrig villkor."""
    forsta, fortsatt = True, False
    for rad in _nfkc(text).replace("\r", "").split("\n"):
        r = _KOMMENTAR.sub("", rad)
        spdx = SPDX_RAD.search(r)
        if spdx and spdx_uttryck_ok(spdx["uttryck"]):     # en tillåten SPDX-rad (granska_text har prövat den)
            r = r[:spdx.start()]
        r = re.sub(r"\s+", " ", re.sub(r"\(?\s*(?:https?://|www\.)\S+", " ", r)).strip()
        if not r:
            fortsatt = False
            continue
        ord_ = re.findall(r"\w+", r)
        if BEGRANSNING.search(r):
            return "NOTICE har en rad som inte är attribution (%r); villkor i en NOTICE nekas" % r[:100]
        if not ord_:
            pass
        elif COPYRIGHT_RAD.match(r) or re.match(r"^copyright\b", r, re.IGNORECASE):
            if len(ord_) > _AGARORD + 4:
                return "NOTICE har en copyright-rad med mer än ägaren (%r); nekas" % r[:100]
            fortsatt = False
        elif _NOTIS_INKLUDERAR.match(r):
            if len(ord_) > 20:
                return "NOTICE har en för lång attributionsrad (%r); nekas" % r[:100]
            fortsatt = not r.endswith(".")
        elif fortsatt and len(ord_) <= 12:
            fortsatt = not r.endswith(".")
        elif forsta and len(ord_) <= 6 and _alnum(repo) and (
                _alnum(r) == _alnum(repo) or (min(len(_alnum(r)), len(_alnum(repo))) >= 3
                                              and (_alnum(repo) in _alnum(r) or _alnum(r) in _alnum(repo)))):
            pass
        else:
            return "NOTICE har text som inte är attribution (%r); nekas" % r[:100]
        forsta = False
    return None


def licenser_i_text(text):
    """De tillåtna licenser som texten är (textmatchning eller SPDX-rader), som en mängd. Tom: ingen av de fyra."""
    t = _nfkc(text)
    platt = re.sub(r"[\s#*/;>|]+", " ", t.lower())
    ut = {spdx for spdx, monster in LICENSTEXT.items() if all(re.search(m, platt) for m in monster)}
    for m in SPDX_RAD.finditer(t):
        if spdx_uttryck_ok(m["uttryck"]):
            ut |= {d for d in re.split(r"[\s()]+", m["uttryck"]) if d in TILLATNA_LICENSER}
    return ut


def licensvarde_ok(v):
    """True om ett licensfält ur ett manifest eller en REUSE-fil bara anger tillåtna licenser."""
    if not isinstance(v, str):
        return False
    s = re.sub(r"\s+", " ", _nfkc(v)).strip()
    if not s:
        return False
    if s.lower() in LICENS_ALIAS:
        return True
    return spdx_uttryck_ok(s.replace("/", " OR "))


def _innehall(info):
    """(text, orsak) ur contents-API:ts svar (base64). Ogiltig UTF-8 och NUL-byte nekas (binärt eller dolt)."""
    if not isinstance(info, dict) or info.get("encoding") != "base64" or not isinstance(info.get("content"), str):
        return None, "innehållet kunde inte läsas (inte base64)"
    try:
        raa = base64.b64decode(info["content"], validate=False)
    except (ValueError, TypeError):
        return None, "innehållet kunde inte läsas (inte base64)"
    try:
        text = raa.decode("utf-8")
    except UnicodeDecodeError:
        return None, "innehållet är inte giltig UTF-8"
    if "\x00" in text:
        return None, "innehållet har en NUL-byte (inte giltig UTF-8-text)"
    return text, None


def _contents(gh, agare, repo, ref, mapp=""):
    sokvag = ("/" + urllib.parse.quote(mapp)) if mapp else ""
    return gh.get("/repos/%s/%s/contents%s?ref=%s" % (agare, repo, sokvag, ref))


def _hamta_fil(gh, agare, repo, ref, sokvag, saknas_ok=False):
    """(text, orsak). Svaret ska vara en vanlig fil med exakt den begärda sökvägen: GitHub följer en symlänk till
    en fil och svarar med målets innehåll och sökväg, och det nekas. Med saknas_ok ger 404 (None, None)."""
    code, info = _contents(gh, agare, repo, ref, sokvag)
    if code == 404 and saknas_ok:
        return None, None
    if code != 200 or not isinstance(info, dict):
        return None, "%s kunde inte läsas (HTTP %s); nekas" % (sokvag, code)
    if info.get("path") != sokvag:
        return None, "%s: GitHub svarade med sökvägen %r, inte den begärda (symlänk?); nekas" % (
            sokvag, str(info.get("path"))[:80])
    if info.get("type") != "file":
        return None, "%s är ingen vanlig fil (typ %s); nekas" % (sokvag, info.get("type"))
    text, o = _innehall(info)
    if o:
        return None, "%s: %s; nekas" % (sokvag, o)
    return text, None


def _vendor(delar):
    return next((d for d in delar[:-1] if d.lower() in VENDOR), None)


def _neka(beslut, orsak):
    return Licensbeslut(False, beslut.spdx, orsak, beslut.url, beslut.fil)


def _filreferens_ok(monster, namn_i_mappen):
    """True om ett manifests license-file/license_files bara pekar på licensfiler i samma mapp (de prövas där)."""
    if not isinstance(monster, str) or not monster.strip() or "/" in monster or "\\" in monster:
        return False
    traffar = [n for n in namn_i_mappen if fnmatchcase(n, monster.strip())]
    return bool(traffar) and all(LICENSFIL.match(n) for n in traffar)


def _utan_kommentarer(text):
    """Python-källan utan kommentarer (tokenize, körs aldrig), eller None när den inte kan läsas som Python."""
    import io
    import tokenize
    try:
        tokens = [t for t in tokenize.generate_tokens(io.StringIO(text).readline) if t.type != tokenize.COMMENT]
        return tokenize.untokenize(tokens)
    except (tokenize.TokenError, SyntaxError, ValueError):
        return None


def manifest_fel(namn, text, namn_i_mappen=()):
    """None om manifestets licensfält bara anger tillåtna licenser (eller saknas), annars orsaken.
    package.json, composer.json, jsr.json, pyproject.toml, setup.cfg, setup.py (läses, körs aldrig), Cargo.toml,
    *.gemspec, pom.xml, *.podspec, *.nuspec, DESCRIPTION (R), *.cabal och mix.exs. XML läses med reguljära uttryck,
    aldrig med en XML-tolk, och DOCTYPE eller ENTITY nekas."""
    n = namn.lower()
    text = _nfkc(text)
    varden, klass, filer = [], [], []
    try:
        if n in ("package.json", "composer.json", "jsr.json"):
            d = json.loads(text)
            if not isinstance(d, dict):
                return "är inte ett JSON-objekt"
            for nyckel in ("license", "licenses"):
                if nyckel in d:
                    v = d[nyckel]
                    varden += [e.get("type") if isinstance(e, dict) else e for e in (v if isinstance(v, list) else [v])]
        elif n in ("pyproject.toml", "cargo.toml"):
            if tomllib is None:
                return "TOML kan inte läsas här"
            d = tomllib.loads(text)
            if n == "pyproject.toml":
                sektioner = (d.get("project"), (d.get("tool") or {}).get("poetry"))
            else:
                sektioner = (d.get("package"), (d.get("workspace") or {}).get("package"))
            for sekt in sektioner:
                if sekt is None:
                    continue
                if not isinstance(sekt, dict):
                    return "har en sektion som inte är en tabell"
                for nyckel in ("license", "license-expression"):
                    if nyckel not in sekt:
                        continue
                    v = sekt[nyckel]
                    if n == "cargo.toml" and v == {"workspace": True}:
                        continue                    # ärvs från arbetsytans rot, som prövas där
                    if isinstance(v, dict):
                        if set(v) - {"text", "file"}:
                            return "license har okända nycklar"
                        if "text" in v:
                            t = v["text"]
                            if not (licensvarde_ok(t) or (isinstance(t, str) and licenser_i_text(t)
                                                          and not granska_text(t))):
                                return "license.text anger ingen tillåten licens"
                        if "file" in v:
                            filer.append(v["file"])
                    else:
                        varden.append(v)
                for nyckel in ("license-file", "license-files"):
                    if nyckel in sekt:
                        v = sekt[nyckel]
                        filer += v if isinstance(v, list) else [v]
                if "classifiers" in sekt:
                    if not isinstance(sekt["classifiers"], list):
                        return "classifiers är ingen lista"
                    klass += sekt["classifiers"]
        elif n == "setup.cfg":
            cp = configparser.RawConfigParser(strict=False, interpolation=None)
            cp.read_string(text)
            if cp.has_section("metadata"):
                for nyckel in ("license", "license_expression"):
                    if cp.has_option("metadata", nyckel):
                        varden.append(cp.get("metadata", nyckel))
                if cp.has_option("metadata", "classifiers"):
                    klass += [r.strip() for r in cp.get("metadata", "classifiers").splitlines() if r.strip()]
                for nyckel in ("license_file", "license_files"):
                    if cp.has_option("metadata", nyckel):
                        filer += [f for f in re.split(r"[\s,]+", cp.get("metadata", nyckel)) if f]
        elif n == "setup.py":
            text = _utan_kommentarer(text)
            if text is None:
                return "kunde inte tolkas (tokenize); nekas"
            nycklar = re.findall(r"\blicense(?:_expression)?\s*=", text)
            litteraler = re.findall(r"\blicense(?:_expression)?\s*=\s*(['\"])([^'\"\n]*)\1", text)
            if len(litteraler) != len(nycklar):
                return "license= är ingen enkel sträng"
            varden += [v for _, v in litteraler]
            klass += re.findall(r"['\"](License\s*::[^'\"]*)['\"]", text)
            if re.search(r"\blicense_files?\s*=", text):
                return "license_files i setup.py prövas inte; nekas"
        elif n.endswith(".gemspec"):
            for m in re.finditer(r"\.licenses?\s*=\s*([^\n]*)", text):
                strangar = re.findall(r"(['\"])([^'\"]*)\1", m[1])
                if not strangar:
                    return "licensfältet är ingen enkel sträng"
                varden += [v for _, v in strangar]
        elif n in ("pom.xml",) or n.endswith(".nuspec"):
            if re.search(r"<!DOCTYPE|<!ENTITY", text, re.IGNORECASE):
                return "har DOCTYPE eller ENTITY; nekas"
            if n == "pom.xml":
                block = re.findall(r"<licenses\b[^>]*>(.*?)</licenses\s*>", text, re.S)
                poster = [p for b in block for p in re.findall(r"<license\b[^>]*>(.*?)</license\s*>", b, re.S)]
                if len(re.findall(r"<license\b", text)) != len(poster):
                    return "har ett <license> som inte kan läsas inom <licenses>"
                for p in poster:
                    namn = re.findall(r"<name>\s*([^<]*?)\s*</name>", p)
                    if len(namn) != 1:
                        return "har ett <license> utan exakt ett <name>"
                    varden.append(namn[0])
            else:
                poster = re.findall(r"<license\b([^>]*)>\s*([^<]*?)\s*</license\s*>", text)
                if len(re.findall(r"<license\b", text)) != len(poster):
                    return "har ett <license> som inte kan läsas"
                if not poster and re.search(r"<licenseUrl\b", text):
                    return "har bara licenseUrl (ingen licens som kan prövas); nekas"
                for attr, v in poster:
                    typ = re.search(r"""\btype\s*=\s*["']([^"']*)["']""", attr)
                    if typ and typ[1] == "expression":
                        varden.append(v)
                    elif typ and typ[1] == "file":
                        filer.append(v)
                    else:
                        return "har ett <license> med okänd typ"
        elif n.endswith(".podspec"):
            for m in re.finditer(r"\.license\s*=\s*([^\n]*)", text):
                v = m[1].strip()
                if v.startswith("{"):
                    typ = re.findall(r"""(?::type\s*=>|\btype:)\s*(['"])([^'"]*)\1""", v)
                    if len(typ) != 1:
                        return "licensfältet har ingen enkel :type"
                    varden.append(typ[0][1])
                elif (lit := re.fullmatch(r"""(['"])([^'"]*)\1""", v)):
                    varden.append(lit[2])
                else:
                    return "licensfältet är ingen enkel sträng"
        elif n == "description":
            falt = re.findall(r"(?m)^License\s*:[ \t]*(.*(?:\n[ \t]+.*)*)", text)
            if len(falt) > 1:
                return "har fler än ett License-fält"
            for f in falt:
                for del_ in re.split(r"\|", re.sub(r"\s+", " ", f)):
                    v = re.sub(r"\+\s*file\s+LICEN[CS]E\s*$", "", del_.strip()).strip()
                    varden.append(v)
        elif n.endswith(".cabal"):
            varden += [v.strip() for v in re.findall(r"(?im)^\s*license\s*:\s*(\S[^\n]*)$", text)]
            for v in re.findall(r"(?im)^\s*license-files?\s*:\s*([^\n]*)$", text):
                filer += [f for f in re.split(r"[\s,]+", v) if f]
        elif n == "mix.exs":
            nycklar = re.findall(r"\blicenses:", text)
            listor = re.findall(r"\blicenses:\s*\[([^\]]*)\]", text)
            if len(listor) != len(nycklar):
                return "licenses: är ingen enkel lista av strängar"
            for lst in listor:
                strangar = re.findall(r'"([^"]*)"', lst)
                if not strangar or re.sub(r'"[^"]*"|[\s,]', "", lst):
                    return "licenses: är ingen enkel lista av strängar"
                varden += strangar
        else:
            return "okänt manifest"
    except (ValueError, TypeError, AttributeError, configparser.Error) as e:
        return "kunde inte tolkas (%s)" % type(e).__name__
    for v in varden:
        if not licensvarde_ok(v):
            return "anger licensen %r, som inte är tillåten" % str(v)[:80]
    for k in klass:
        k = re.sub(r"\s*::\s*", " :: ", str(k)).strip()
        if k.startswith("License ::") and k not in KLASSIFICERARE:
            return "har klassificeraren %r, som inte är tillåten" % k[:80]
    for f in filer:
        if not _filreferens_ok(f, namn_i_mappen):
            return "pekar på licensfilen %r, som inte är en licensfil i samma mapp" % str(f)[:80]
    return None


def reuse_fel(namn, text):
    """None om en REUSE-fil (REUSE.toml eller .reuse/dep5) bara anger tillåtna licenser, annars orsaken."""
    text = _nfkc(text)
    if namn.lower() == "reuse.toml":
        if tomllib is None:
            return "TOML kan inte läsas här"
        try:
            d = tomllib.loads(text)
        except ValueError:
            return "kunde inte tolkas"
        varden = []

        def samla(x):
            if isinstance(x, dict):
                for k, v in x.items():
                    if k == "SPDX-License-Identifier":
                        varden.extend(v if isinstance(v, list) else [v])
                    else:
                        samla(v)
            elif isinstance(x, list):
                for v in x:
                    samla(v)
        samla(d)
    else:
        varden = [m[1].strip() for m in re.finditer(r"(?m)^License:[ \t]*(\S[^\n]*)$", text)]
    for v in varden:
        if not licensvarde_ok(v):
            return "anger licensen %r, som inte är tillåten" % str(v)[:80]
    return None


def _ar_undermodul(x):
    """contents-API:t listar en undermodul som typ file: git_url pekar på /git/trees/, eller size 0 utan download_url."""
    git_url = x.get("git_url")
    return (isinstance(git_url, str) and "/git/trees/" in git_url) or \
        (x.get("size") == 0 and "download_url" in x and x["download_url"] is None)


def _licensfil_fel(text, licenser):
    """None om licensfilen är mallen för licenser plus copyright-raden och fyllorden (_FYLLORD), annars orsaken.
    Vitlista: varje annat ord, oavsett hur få, nekas ("No commercial use" är tre ord)."""
    rest = mallrest(text, licenser)
    if rest:
        return "har text utöver licensmallen (%d ord, t.ex. %r); tilläggsvillkor nekas" % (
            len(rest), " ".join(rest[:12]))
    return None


def _granska_mapp(gh, agare, repo, ref, mapp, lista, nasta, nasta_typ, upptackt=None, spdx=None, notiser=None):
    """None om mappen (roten när mapp är tom) håller, annars orsaken. Prövar listningen (inga symlänkar eller
    undermoduler, nästa steg mot filen finns med rätt typ och varje post har sin egen sökväg), varje licensfil
    (vitlistan: GitHubs klassning för rotens licensfil, annars textmatchning), LICENSES/, manifestens licensfält,
    REUSE-filerna och, i en undermapp, README."""
    var = (mapp + "/") if mapp else ""
    vem = ("mappen " + mapp) if mapp else "roten"
    if not isinstance(lista, list):
        return "%s kunde inte läsas; nekas" % vem
    if len(lista) >= MAX_LISTNING:
        return ("%s har %d poster; GitHub listar högst %d per mapp, så listningen kan vara avkortad; nekas"
                % (vem, len(lista), MAX_LISTNING))
    for x in lista:
        if not isinstance(x, dict) or not isinstance(x.get("name"), str) or not x["name"] \
                or x.get("path") != var + x["name"]:
            return "%s har en post utan namn eller med fel sökväg; nekas" % vem
        if x.get("type") not in ("file", "dir"):
            return "%s har %s (typ %s); symlänkar och undermoduler nekas" % (vem, x["name"], x.get("type"))
        if x["type"] == "file" and _ar_undermodul(x):
            return "%s har %s, som är en undermodul (git_url mot /git/trees/ eller utan download_url); nekas" % (
                vem, x["name"])
    nast = [x for x in lista if x["name"] == nasta]
    if len(nast) != 1 or nast[0]["type"] != nasta_typ:
        return "%s: %s står inte som %s i listningen; nekas" % (vem, nasta, "fil" if nasta_typ == "file" else "mapp")
    namn_i_mappen = [x["name"] for x in lista]
    licensfiler = [x for x in lista if LICENSFIL.match(x["name"])]
    licensmappar = [x for x in lista if LICENSMAPP.match(x["name"])]
    manifest = [x for x in lista if MANIFEST.match(x["name"])]
    reuse = [x for x in lista if REUSE_TOML.match(x["name"])]
    reuse_mapp = [x for x in lista if x["name"] == ".reuse"]
    readme = [x for x in lista if mapp and README.match(x["name"])]
    if len(licensfiler) + len(manifest) + len(reuse) + len(readme) > MAX_ROTFILER:
        return "%s har fler än %d licensfiler, manifest och README; nekas" % (vem, MAX_ROTFILER)

    def lic(namn, detalj):
        return ("mappen %s har en egen licensfil (%s): %s" % (mapp, namn, detalj) if mapp
                else "licensfilen %s: %s" % (namn, detalj))

    for x in licensfiler:
        namn = x["name"]
        if GPL_NAMN.search(namn):
            return lic(namn, "GPL till namnet (GPL-familjen); nekas")
        text, o = _hamta_fil(gh, agare, repo, ref, var + namn)
        if o:
            return lic(namn, o)
        if (o := granska_text(text)):
            return lic(namn, o + "; nekas")
        if NOTICE.match(namn):          # Apache NOTICE: attribution, ingen licenstext; rapporten ska återge den
            if (o := notis_fel(text, repo)):
                return lic(namn, o)
            if notiser is not None:
                notiser.append((var + namn, notis_rader(text)))
            continue
        licenser = licenser_i_text(text)
        if not mapp and upptackt == namn and spdx:
            licenser = licenser | {spdx}
        if not licenser:
            return lic(namn, "matchar ingen tillåten licens (MIT, Apache-2.0, Unlicense, WTFPL); nekas")
        if (o := _licensfil_fel(text, licenser)):
            return lic(namn, o)
    for x in licensmappar:
        if x["type"] != "dir":
            return "%s%s är ingen mapp; nekas" % (var, x["name"])
        lm = x["name"] + "/"
        code, innehall = _contents(gh, agare, repo, ref, var + x["name"])
        if code != 200 or not isinstance(innehall, list) or not innehall or len(innehall) > MAX_ROTFILER:
            return lic(lm, "mappen kunde inte läsas eller är tom (HTTP %s); nekas" % code)
        for f in innehall:
            fnamn = str(f.get("name") or "") if isinstance(f, dict) else ""
            stam = re.sub(r"\.(?:txt|md)$", "", fnamn, flags=re.IGNORECASE)
            if stam not in TILLATNA_LICENSER or f.get("type") != "file":
                return lic(lm, "har licensen %s, som inte är tillåten" % (fnamn or "?"))
            text, o = _hamta_fil(gh, agare, repo, ref, "%s%s/%s" % (var, x["name"], fnamn))
            if o:
                return lic(lm, o)
            if (o := granska_text(text)) or stam not in licenser_i_text(text):
                return lic(lm, "%s är inte %s (%s); nekas" % (fnamn, stam, o or "texten matchar inte"))
            if (o := _licensfil_fel(text, {stam})):
                return lic(lm, "%s %s" % (fnamn, o))
    for x in manifest + reuse:
        text, o = _hamta_fil(gh, agare, repo, ref, var + x["name"])
        if o:
            return o
        o = manifest_fel(x["name"], text, namn_i_mappen) if MANIFEST.match(x["name"]) else reuse_fel(x["name"], text)
        if o:
            return "%s%s %s; nekas" % (var, x["name"], o)
    for x in reuse_mapp:
        if x["type"] != "dir":
            return "%s.reuse är ingen mapp; nekas" % var
        text, o = _hamta_fil(gh, agare, repo, ref, var + ".reuse/dep5", saknas_ok=True)
        if o:
            return o
        if text is not None and (o := reuse_fel("dep5", text)):
            return "%s.reuse/dep5 %s; nekas" % (var, o)
    for x in readme:
        text, o = _hamta_fil(gh, agare, repo, ref, var + x["name"])
        if o:
            return o
        if (o := granska_text(text)):
            return "%s%s i en undermapp: %s; nekas" % (var, x["name"], o)
    return None


def licens_for_fil(agare, repo, ref, fil, gh=None):
    """Licensbeslut för en enskild fil på exakt commit. Allt som inte kan bekräftas nekas:
    repots licens (först), repot under exakt det namnet, commiten nåbar från standardgrenen, inga vendor-mappar,
    filen på exakt den sökvägen (ingen symlänk) och dess innehåll, och i roten och varje mapp på vägen dit:
    inga symlänkar, bara licensfiler, manifest och REUSE-filer med tillåtna licenser och ingen README om GPL."""
    gh = gh or GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    if ref is None or not isinstance(ref, str) or not SHA.fullmatch(ref):
        return Licensbeslut(False, None, "källan måste vara låst till en full commit")
    delar = _ren_fil(fil)
    if delar is None:
        return Licensbeslut(False, None, "ogiltig sökväg till filen")
    if (v := _vendor(delar)):
        return Licensbeslut(False, None, "filen ligger under %s/ (vendorad kod från någon annan); nekas" % v)
    beslut = licens(agare, repo, ref, gh)
    if not beslut.tillaten:
        return beslut

    code, info = gh.get("/repos/%s/%s" % (agare, repo))
    namn = info.get("full_name") if isinstance(info, dict) else None
    if code != 200 or not isinstance(namn, str) or namn.lower() != ("%s/%s" % (agare, repo)).lower():
        return _neka(beslut, "repot %s/%s svarar inte under exakt det namnet (HTTP %s, %s); nekas"
                     % (agare, repo, code, namn if isinstance(namn, str) else "inget namn"))
    standard = info.get("default_branch")
    if not isinstance(standard, str) or not standard:
        return _neka(beslut, "repots standardgren kunde inte läsas; nekas")
    code, jfr = gh.get("/repos/%s/%s/compare/%s...%s" % (agare, repo, urllib.parse.quote(standard, safe=""), ref))
    status = jfr.get("status") if isinstance(jfr, dict) else None
    if code != 200 or status not in ("behind", "identical"):
        return _neka(beslut, "commiten nås inte från standardgrenen %s (HTTP %s, %s); nekas" % (standard, code, status))

    text, o = _hamta_fil(gh, agare, repo, ref, "/".join(delar))
    if o:
        return _neka(beslut, "filen: " + o)
    if (o := granska_text(text)):
        return _neka(beslut, "filen: " + o + "; nekas")
    notiser = []
    for i in range(len(delar)):
        mapp = "/".join(delar[:i])
        code, lista = _contents(gh, agare, repo, ref, mapp)
        if code != 200 or not isinstance(lista, list):
            return _neka(beslut, "%s kunde inte läsas (HTTP %s); nekas" % (("mappen " + mapp) if mapp else "roten", code))
        typ = "file" if i == len(delar) - 1 else "dir"
        if (o := _granska_mapp(gh, agare, repo, ref, mapp, lista, delar[i], typ, beslut.fil, beslut.spdx, notiser)):
            return _neka(beslut, o)
    return dataclasses.replace(beslut, notiser=tuple(notiser))


# ---------------------------------------------------------------- målprojekten

def kontrakt():
    return json.loads(KONTRAKT.read_text(encoding="utf-8"))


def projekt_fran_kontrakt(k=None):
    """{gemener: visningsnamn} för målprojekten i kontraktet, med alias."""
    k = k or kontrakt()
    ut = {}
    for p in k["malprojekt"]:
        for n in [p["namn"], *p.get("alias", [])]:
            ut[n.strip().lower()] = p["namn"]
    return ut


def projekt_fran_db(url, nyckel, get=None):
    """{gemener: namn} för aktiva projekt i board_projects (importerade projekt). Ett fel ger {} (bara kontraktet)."""
    if not url or not nyckel:
        return {}
    adress = url.rstrip("/") + "/rest/v1/board_projects?select=name&status=eq.aktiv"
    if get is None:
        def get(a):
            req = urllib.request.Request(a, headers={"apikey": nyckel, "Authorization": "Bearer " + nyckel})
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.loads(r.read(1_000_000).decode("utf-8"))
    try:
        rader = get(adress)
    except Exception:  # noqa: BLE001  databasen är ett tillägg; utan den gäller kontraktet
        return {}
    return {r["name"].strip().lower(): r["name"].strip() for r in rader or []
            if isinstance(r, dict) and isinstance(r.get("name"), str) and r["name"].strip()}


def malprojekten(db=None):
    """Kontraktets målprojekt plus aktiva projekt i databasen när den finns (SUPABASE_URL och nyckeln)."""
    ut = projekt_fran_kontrakt()
    if db is None:
        db = projekt_fran_db(os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SERVICE_ROLE_KEY"))
    for k, n in db.items():
        ut.setdefault(k, n)
    return ut


# ---------------------------------------------------------------- rapporten

def las_rapport(text):
    """(fält, fel). fält är {namn: värde} ur avsnittet med rubriken; fel är en lista."""
    if not isinstance(text, str):
        return {}, ["PR-texten saknas"]
    raa = text.replace("\r\n", "\n").split("\n")
    rader = [_nfkc(r) for r in raa]                   # alla textkontroller på NFKC utan formattecken
    rubriker = [i for i, r in enumerate(rader) if r.strip() == RUBRIK]
    if not rubriker:
        return {}, ["avsnittet \"%s\" saknas" % RUBRIK]
    start = rubriker[0]
    falt, fel, aktuell = {}, [], None
    if any(unicodedata.category(c) == "Cf" for c in raa[start]):
        fel.append("rubriken har osynliga formattecken (Cf, t.ex. nollbredd); skriv om utan dem")
    if len(rubriker) > 1:
        fel.append("avsnittet \"%s\" står mer än en gång" % RUBRIK)
    if "<!--" in "\n".join(rader):
        fel.append("PR-texten har en HTML-kommentar (<!--); dold text godtas inte")
    monster = re.compile(r"^\s*[*-]\s+\*\*(?P<namn>[^*]+?):\*\*\s*(?P<varde>.*)$")
    for rad_raa, r in zip(raa[start + 1:], rader[start + 1:]):
        if r.lstrip().startswith("#"):
            break
        if any(unicodedata.category(c) == "Cf" for c in rad_raa):
            fel.append("rapportavsnittet har osynliga formattecken (Cf, t.ex. nollbredd); skriv om utan dem")
        if "](" in r:
            fel.append("rapportavsnittet har en markdown-länk ](...); skriv adresserna rakt ut")
        m = monster.match(r)
        if m:
            namn = m.group("namn").strip()
            if namn not in FALT:
                fel.append("okänt fält %r (bara de sex fälten; inga andra tecken i fältnamnen)" % namn
                           if namn.isascii() else "fältnamnet %r har tecken utanför ASCII som inte hör till fälten"
                           % namn.encode("unicode_escape").decode("ascii"))
                aktuell = None
                continue
            if namn in falt:
                fel.append("fältet %s står två gånger" % namn)
            aktuell = namn
            falt[namn] = m.group("varde").strip()
        elif not r.strip():
            aktuell = None      # en tom rad avslutar fältet
        elif aktuell and r[:1] in (" ", "\t"):
            falt[aktuell] = (falt[aktuell] + " " + r.strip()).strip()   # indragen fortsättningsrad
        else:
            aktuell = None
    for namn in FALT:
        if namn not in falt:
            fel.append("fältet %s saknas" % namn)
        elif len(falt[namn]) < 2:
            fel.append("fältet %s är tomt" % namn)
    return falt, fel


def _rensa(v):
    return re.sub(r"[`*_]", "", v or "").strip()


def validera_rapport(text, projekt=None):
    """(ok, fel, källor). källor är [(ägare, repo, commit, fil)] ur fältet Varifrån (Källa)."""
    falt, fel = las_rapport(text)
    if not falt:
        return False, fel, []
    projekt = projekt if projekt is not None else malprojekten()

    mal = _rensa(falt.get("Målprojekt"))
    if mal and mal.lower() not in projekt:
        fel.append("Målprojekt %r är inget av målprojekten (%s)" % (mal, ", ".join(sorted(set(projekt.values())))))

    for namn in ("Vad har hämtats", "Gjorda anpassningar"):
        if namn in falt and len(_rensa(falt[namn])) < MIN_TEXT:
            fel.append("fältet %s är för kort (minst %d tecken)" % (namn, MIN_TEXT))

    varfor = falt.get("Varför", "")
    if "Varför" in falt and not (ISSUE.search(varfor) or BACKLOG.search(varfor)):
        fel.append("Varför ska länka till ett issue (#N eller https://github.com/.../issues/N) eller en backlogpost (docs/...md)")

    kalla = falt.get("Varifrån (Källa)", "")
    kallor = [(m["agare"], m["repo"], m["ref"], m["fil"]) for m in KALLA_URL.finditer(kalla)]
    if "Varifrån (Källa)" in falt:
        if not kallor:
            fel.append("Varifrån (Källa) ska ha full URL till filen: https://github.com/ägare/repo/blob/<full commit>/<fil>")
        repon = {(a.lower(), r.lower()) for a, r, _, _ in kallor}
        andra = {(m["agare"].lower(), m["repo"].lower()) for m in REPO_URL.finditer(kalla)} - repon
        if len(repon) > 1 or (repon and andra):
            fel.append("Varifrån (Källa) ska peka på ett enda repo; en källa per PR")
        elif len(kallor) > 1:
            fel.append("Varifrån (Källa) ska ha exakt en fil-URL; en källa per PR")
        if any(_vendor(_ren_fil(f) or ("x",)) for _, _, _, f in kallor):
            fel.append("Varifrån (Källa) ligger under vendor/, third_party/, external/, deps/ eller node_modules/")
        if any(_ren_fil(f) is None for _, _, _, f in kallor):
            fel.append("Varifrån (Källa) har en ogiltig filsökväg")

    lankar = len(KODLANK.findall(_nfkc(text)))
    if lankar > 1:
        fel.append("PR-texten pekar på kod på %d ställen; exakt en källa per PR (bara fältet Varifrån (Källa))" % lankar)

    lic = _rensa(falt.get("Licens"))
    if "Licens" in falt:
        spdx = _TILLATNA_LAG.get(lic.lower())
        ok, orsak = bedom_spdx(spdx or lic)
        if not ok:
            fel.append("Licens: " + orsak)
    return not fel, fel, kallor


def _jamforbar(v):
    """Texten med blanksteg ihopslagna, inget annat: attributionen ska stå ordagrant (samma skiftläge och tecken)."""
    return re.sub(r"\s+", " ", _nfkc(v or "")).strip()


def validera_pr(text, gren=None, filer=None, gh=None, projekt=None, lagen=None):
    """(ok, fel) för en scout-PR: grenen, rapporten, de ändrade filerna och, med gh, licensen på GitHub.
    filer är [(sökväg, status)] ur PR:ens fillista; en sökväg utan status räknas som ändrad och nekas.
    lagen är {sökväg: filläge} ur git-trädet på PR:ens head (scout_lagen); bara 100644 och 100755 godtas.
    En Apache NOTICE i källans rot eller på vägen ska återges i fältet Gjorda anpassningar."""
    fel = []
    if gren is not None and not (isinstance(gren, str) and GREN.fullmatch(gren)):
        fel.append("grenen ska heta zeus-scout/<funktion> (gemener, siffror och bindestreck)")
    ok, rfel, kallor = validera_rapport(text, projekt)
    fel += rfel
    for post in filer or []:
        f, status = post if isinstance(post, tuple) and len(post) == 2 else (post, None)
        if (o := egen_grind(f) or vitlista(f, status, gren)):
            fel.append("%s: %s" % (f, o))
        elif lagen is not None and lagen.get(f) not in TILLATNA_LAGEN:
            fel.append("%s: filläget %s godtas inte (bara vanliga filer, 100644 eller 100755; symlänkar och "
                       "undermoduler nekas)" % (f, lagen.get(f) or "saknas i git-trädet"))
    if gh is not None and ok:
        falt, _ = las_rapport(text)
        angiven = _TILLATNA_LAG.get(_rensa(falt.get("Licens")).lower())
        for agare, repo, ref, fil in kallor:
            b = licens_for_fil(agare, repo, ref, fil, gh)
            if not b.tillaten:
                fel.append("%s/%s: %s" % (agare, repo, b.orsak))
            elif b.spdx != angiven:
                fel.append("%s/%s: licensen på GitHub är %s, rapporten säger %s" % (agare, repo, b.spdx, angiven))
            else:
                anp = _jamforbar(falt.get("Gjorda anpassningar"))
                for sokvag, rader in b.notiser:
                    saknas = [r for r in rader if _jamforbar(r) not in anp]
                    if saknas:
                        fel.append("%s/%s: %s är en Apache NOTICE; Gjorda anpassningar ska återge attributionen "
                                   "(%s)" % (agare, repo, sokvag, "; ".join(saknas)[:200]))
    return not fel, fel


TILLATNA_LAGEN = frozenset({"100644", "100755"})


def scout_lagen(gh, repo, sha):
    """{sökväg: filläge} för allt under scout/ i git-trädet på commiten sha (PR:ens head), eller None när trädet
    inte kan läsas eller är avkortat. Ett läge 120000 (symlänk) eller 160000 (undermodul) nekas av validera_pr."""
    if not isinstance(sha, str) or not SHA.fullmatch(sha):
        return None
    code, rot = gh.get("/repos/%s/git/trees/%s" % (repo, sha))
    if code != 200 or not isinstance(rot, dict) or rot.get("truncated") or not isinstance(rot.get("tree"), list):
        return None
    scout = [x for x in rot["tree"] if isinstance(x, dict) and x.get("path") == "scout"]
    if not scout:
        return {}
    if len(scout) != 1 or scout[0].get("type") != "tree" or not SHA.fullmatch(str(scout[0].get("sha"))):
        return None
    code, trad = gh.get("/repos/%s/git/trees/%s?recursive=1" % (repo, scout[0]["sha"]))
    if code != 200 or not isinstance(trad, dict) or trad.get("truncated") or not isinstance(trad.get("tree"), list):
        return None
    return {"scout/" + x["path"]: x.get("mode") for x in trad["tree"]
            if isinstance(x, dict) and isinstance(x.get("path"), str) and x.get("type") != "tree"}


# En scout-PR får aldrig ändra sin egen grind eller något som styr Zeus. Självbyggets nekade lista
# (cloud/sjalvvakt.py) gäller också; den läses som data (ast), så att CI inte importerar molnets moduler.
# Vitlistan gäller först (vitlista): en scout-PR får bara lägga till nya filer under scout/<funktion>/, där
# <funktion> är grenens namn. Svartlistan nedan (egen_grind) gäller dessutom, som ett andra lager.
SCOUT_FIL = re.compile(r"scout/(?P<funktion>[a-z0-9][a-z0-9-]{1,48}[a-z0-9])/(?:[A-Za-z0-9_][A-Za-z0-9._-]*/){0,4}"
                       r"[A-Za-z0-9_][A-Za-z0-9._-]*")
EGNA = ("scripts/zeus_scout.py", "tests/test_zeus_scout.py", "contracts/zeus/scout.v1.json",
        "cloud/sjalvvakt.py", "cloud/github_app.py", "tests/test_contracts.py", "sites-admin/build.mjs")
EGNA_MAPPAR = (".github/", ".claude/", ".githooks/", ".devcontainer/", "supabase/", "contracts/", "scripts/",
               "cloud/", "docs/zeus/")
EGNA_NAMN = ("codeowners", "requirements*", "package.json", "package-lock.json", "npm-shrinkwrap.json", "yarn.lock",
             "pnpm-lock.yaml", "*.lock", "deno.json", "deno.jsonc", "pyproject.toml", "setup.py", "setup.cfg",
             "cargo.toml", "go.mod", "go.sum", "gemfile", "*.gemspec", "composer.json", "makefile", "gnumakefile",
             "*.mk", "dockerfile", "dockerfile.*", "*.dockerfile", "containerfile", "docker-compose*", "compose.y*ml",
             "agents.md", "claude.md", ".github", ".claude", ".githooks", ".devcontainer")
SJALVVAKT = ROOT / "cloud" / "sjalvvakt.py"
_SJALVVAKT_LISTOR = ("NEKADE_MAPPAR", "NEKADE_FILER", "NEKADE_MONSTER", "NEKADE_NAMN", "NEKADE_DELAR")


def sjalvvakt_listor(fil=None):
    """Självbyggets nekade listor ur cloud/sjalvvakt.py, utan att köra filen. Fel ger None (allt nekas)."""
    try:
        trad = ast.parse(Path(fil or SJALVVAKT).read_text(encoding="utf-8"))
        ut = {}
        for nod in trad.body:
            if isinstance(nod, ast.Assign) and len(nod.targets) == 1 and isinstance(nod.targets[0], ast.Name) \
                    and nod.targets[0].id in _SJALVVAKT_LISTOR:
                ut[nod.targets[0].id] = tuple(str(x).lower() for x in ast.literal_eval(nod.value))
        return ut if set(ut) == set(_SJALVVAKT_LISTOR) else None
    except (OSError, ValueError, SyntaxError, TypeError):
        return None


def egen_grind(path, listor=None):
    """None om en scout-PR får ändra filen, annars orsaken."""
    p = (path or "").strip().lstrip("/").lower() if isinstance(path, str) else ""
    delar = p.split("/")
    if not p or "\\" in p or "\x00" in p or any(d in ("", ".", "..") for d in delar):
        return "ogiltig sökväg"
    listor = listor if listor is not None else sjalvvakt_listor()
    if listor is None:
        return "självbyggets nekade lista (cloud/sjalvvakt.py) kunde inte läsas; allt nekas"
    if p in EGNA or p in listor["NEKADE_FILER"] or any(fnmatchcase(p, m) for m in listor["NEKADE_MONSTER"]):
        return "en scout-PR ändrar aldrig scoutens egen grind eller självbyggets spärrar"
    if any(p.startswith(m) for m in EGNA_MAPPAR + listor["NEKADE_MAPPAR"]):
        return ("en scout-PR ändrar aldrig .github/, .claude/, .githooks/, .devcontainer/, supabase/, contracts/, "
                "scripts/, cloud/ eller docs/zeus/")
    if any(d in listor["NEKADE_DELAR"] or d in VENDOR for d in delar[:-1]) or delar[-1] in listor["NEKADE_DELAR"]:
        return "en scout-PR vendorar aldrig kod (vendor/, third_party/, external/, deps/, node_modules/, .git)"
    if any(fnmatchcase(d, m) for d in delar for m in EGNA_NAMN + listor["NEKADE_NAMN"]):
        return ("en scout-PR ändrar aldrig CODEOWNERS, beroenden och lockfiler, Makefile, Dockerfile, AGENTS.md, "
                "CLAUDE.md, nycklar eller hemligheter")
    return None


def vitlista(path, status, gren):
    """None om en scout-PR får ha filen: en ny fil (status added) under scout/<funktion>/ för grenens funktion."""
    if status != "added":
        return "en scout-PR får bara lägga till nya filer (status %s); den ändrar, döper om eller tar aldrig bort" % (
            status or "okänd")
    m = SCOUT_FIL.fullmatch(path) if isinstance(path, str) else None
    funktion = gren[len(GREN_PREFIX):] if isinstance(gren, str) and GREN.fullmatch(gren) else None
    if not m or funktion is None or m["funktion"] != funktion:
        return "en scout-PR får bara lägga till filer under scout/<funktion>/ (grenens namn, ASCII, inga dolda filer)"
    return None


# ---------------------------------------------------------------- auto-merge

def _normalisera(text):
    """NFKC och utan formattecken (Cf, t.ex. nollbredd) och variationsväljare, med blanksteg ihopslagna."""
    return re.sub(r"\s+", " ", _nfkc(text))


def ar_scoutgren(gren):
    if not isinstance(gren, str):
        return False
    g = _normalisera(gren).strip()
    if g.startswith("refs/heads/"):
        g = g[len("refs/heads/"):]
    return g.lower().startswith(GREN_PREFIX)


def scout_hinder(gren, text=None):
    """Orsaken till att PR:en aldrig får auto-mergas, eller None. Scout-PR:er granskas alltid av en människa."""
    if ar_scoutgren(gren):
        return "Zeus Scout-PR (zeus-scout/*) mergas aldrig automatiskt; en människa granskar"
    if isinstance(text, str) and "zeus scout rapport" in _normalisera(text).lower():
        return "PR:en har en Zeus Scout Rapport och mergas aldrig automatiskt; en människa granskar"
    return None


# ---------------------------------------------------------------- CLI

def _filer(gh, repo, nr):
    ut, sida = [], 1
    while sida <= 30:
        code, svar = gh.get("/repos/%s/pulls/%d/files?per_page=100&page=%d" % (repo, nr, sida))
        if code != 200 or not isinstance(svar, list):
            return None
        for f in svar:
            if not isinstance(f, dict):
                return None
            status = f.get("status") if isinstance(f.get("status"), str) else None
            ut += [(f.get("filename"), status)] + ([(f["previous_filename"], status)] if f.get("previous_filename") else [])
        if len(svar) < 100:
            return ut
        sida += 1
    return None


def _kod(v, n=200):
    """Ett värde som inline-kod i stegets sammanfattning: bara utskrivbar ASCII, utan backticks och radbrytningar."""
    v = "".join(c if 32 <= ord(c) < 127 and c != "`" else "?" for c in str(v))[:n]
    return "`%s`" % v if v else "(tomt)"


def skriv_sammanfattning(fil, text, ok, fel, filer=None):
    """Skriver de prövade värdena till $GITHUB_STEP_SUMMARY (när den finns). Bara strukturerade fält, som kod."""
    if not fil:
        return
    falt, _ = las_rapport(text)
    kallor = [(m["agare"], m["repo"], m["ref"], m["fil"]) for m in KALLA_URL.finditer(falt.get("Varifrån (Källa)", ""))]
    rader = ["### Zeus Scout: prövade värden", "",
             "| Fält | Värde |", "|---|---|",
             "| Resultat | %s |" % ("godkänd" if ok else "avvisad"),
             "| Målprojekt | %s |" % _kod(_rensa(falt.get("Målprojekt"))),
             "| Licens (rapporten) | %s |" % _kod(_rensa(falt.get("Licens")))]
    for agare, repo, ref, f in kallor[:3]:
        rader += ["| Källa: repo | %s |" % _kod(agare + "/" + repo), "| Källa: commit | %s |" % _kod(ref),
                  "| Källa: fil | %s |" % _kod(f)]
    if filer is not None:
        rader.append("| Ändrade filer | %d |" % len(filer))
    if fel:
        rader += ["", "Fel:", ""] + ["- " + _kod(f, 300) for f in fel[:30]]
    try:
        with open(fil, "a", encoding="utf-8") as ut:
            ut.write("\n".join(rader) + "\n")
    except OSError:
        pass


def main(argv=None):
    import argparse
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="kommando", required=True)
    v = sub.add_parser("validera", help="validera en scout-PR (texten i PR_BODY, grenen i PR_HEAD_REF)")
    v.add_argument("--pr", type=int, required=True)
    v.add_argument("--repo", required=True)
    v.add_argument("--utan-github", action="store_true", help="pröva bara texten (lokalt)")
    lic = sub.add_parser("licens", help="licensbeslut för ägare/repo")
    lic.add_argument("repo")
    lic.add_argument("--ref")
    a = ap.parse_args(argv)
    if a.kommando == "licens":
        agare, _, repo = a.repo.partition("/")
        b = licens(agare, repo, a.ref)
        print(json.dumps(b.__dict__, ensure_ascii=False))
        return 0 if b.tillaten else 1
    gh = None if a.utan_github else GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    filer = lagen = None
    if gh is not None:
        filer = _filer(gh, a.repo, a.pr)
        if filer is None:
            print("zeus-scout: PR:ens filer kunde inte läsas; nekas", file=sys.stderr)
            return 1
        code, pr = gh.get("/repos/%s/pulls/%d" % (a.repo, a.pr))
        head = (pr.get("head") or {}).get("sha") if code == 200 and isinstance(pr, dict) else None
        lagen = scout_lagen(gh, a.repo, head) if isinstance(head, str) else None
        if lagen is None:
            print("zeus-scout: filägena på PR:ens head kunde inte läsas (git-trädet); nekas", file=sys.stderr)
            return 1
    text = os.environ.get("PR_BODY", "")
    ok, fel = validera_pr(text, os.environ.get("PR_HEAD_REF"), filer, gh, lagen=lagen)
    skriv_sammanfattning(os.environ.get("GITHUB_STEP_SUMMARY"), text, ok, fel, filer)
    if ok:
        print("zeus-scout: rapporten, källan och licensen är godkända")
        return 0
    for f in fel:
        print("zeus-scout: " + f, file=sys.stderr)
    print("zeus-scout: PR:en avvisas tills rapporten är rättad (se .claude/skills/zeus-scout/SKILL.md)", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
