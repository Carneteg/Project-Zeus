-- Fristående från tabellinnehållet och från inspelade agentsvar.
do $fyndprov$
declare
  f constant jsonb := '{
    "roll":"jurist","kategori":"oklar_tid","objekt":"villkor","allvar":"stoppar",
    "påstående":"Uppsägningstid saknas.","belägg":"docs/avtal.md:3","beläggtyp":"fil_rad",
    "verifieringsgrad":"verifierat","åtgärd":"Ange tid.","prov":"Läs villkoren på nytt."
  }';
  x jsonb;
  b jsonb;
  k text;
begin
  if public.zeus_panel_bedom_469('[]')->>'utfall' <> 'KÖR'
    or public.zeus_panel_bedom_469(null)->>'utfall' = 'KÖR'
    or public.zeus_panel_bedom_469('{}')->>'utfall' = 'KÖR' then
    raise exception '469: tomt svar eller ogiltig lista';
  end if;
  b := public.zeus_panel_bedom_469(jsonb_build_array(f));
  if b->>'utfall' <> 'ÄNDRA' or b->'utlosare' <> '[]' or b#>>'{atgarder,0,mall}' is null
    or b->'raknade' <> jsonb_build_array(f) then
    raise exception '469: juridisk rättelse utan ägarkort %', b;
  end if;
  b := public.zeus_panel_bedom_469('[{},null,{"roll":"fel","objekt":"fel","utfall":"KÖR"}]');
  if jsonb_array_length(b->'fel') <> 22 or b->'raknade' <> '[]' or b->>'utfall' = 'KÖR' then
    raise exception '469: alla fel i ett svar %', b;
  end if;
  for x in select value from jsonb_array_elements('[
    {"belägg":null},{"belägg":"../test:2"},{"belägg":"docs/a:0"},{"belägg":" "},
    {"beläggtyp":"url","belägg":"https://"},
    {"beläggtyp":"frånvaro","belägg":"https://exempel.test/"},
    {"beläggtyp":"frånvaro","belägg":{"url":"https://exempel.test/","statuskod":"404"}},
    {"beläggtyp":"frånvaro","belägg":{"url":"https://exempel.test/","statuskod":600}},
    {"beläggtyp":"frånvaro","belägg":{"url":"https://exempel.test/"}},
    {"beläggtyp":"frånvaro","belägg":{"statuskod":404}}
  ]') loop
    b := public.zeus_panel_bedom_469(jsonb_build_array(f || x || '{"kategori":"bk_b_5"}'::jsonb));
    if jsonb_array_length(b->'obelagt') <> 1 or b->'raknade' <> '[]' or b->'utlosare' <> '[]' then
      raise exception '469: ogiltigt belägg %', b;
    end if;
  end loop;
  for x in select value from jsonb_array_elements('[
    {"beläggtyp":"frånvaro","belägg":{"url":"https://exempel.test/avtal","statuskod":404}},
    {"beläggtyp":"frånvaro","belägg":"avtal.md:13"},
    {"beläggtyp":"url","belägg":"https://exempel.test/avtal"}
  ]') loop
    b := public.zeus_panel_bedom_469(jsonb_build_array(f || x));
    if jsonb_array_length(b->'raknade') <> 1 or b->>'utfall' <> 'ÄNDRA' then
      raise exception '469: giltigt stopp %', b;
    end if;
  end loop;
  b := public.zeus_panel_bedom_469(jsonb_build_array(f || '{"allvar":"risk","verifieringsgrad":"okänt"}'::jsonb));
  if b->>'utfall' <> 'VÄNTA' or jsonb_array_length(b->'raknade') <> 1 then
    raise exception '469: okänt räknas som brist %', b;
  end if;
  foreach k in array array['individuell_ekonomi','individuell_juridik','individuell_halsa','individuell_spel','tillstandsplikt'] loop
    x := f || jsonb_build_object('objekt','radgivning','kategori',k);
    b := public.zeus_panel_bedom_469(jsonb_build_array(x,x));
    if b->'utlosare' <> jsonb_build_array(k) or b->>'utfall' <> 'VÄNTA'
      or b->'kraver_jurist' <> 'true' or b->'atgarder' <> '[]' then
      raise exception '469: en juridisk utlösare %', b;
    end if;
  end loop;
end $fyndprov$;

do $jurist$
declare
  f constant jsonb := '{
    "roll":"jurist","objekt":"kalldata","allvar":"stoppar",
    "påstående":"Källans rättigheter är oklara.","belägg":"data/licens.md:1","beläggtyp":"fil_rad",
    "verifieringsgrad":"verifierat","åtgärd":"Klargör villkoren.","prov":"Granska upplåtelsen."
  }';
  k text;
  b jsonb;
begin
  if not exists(select from zeus_rad_skills where id='jurist' and panel_version_469=1
      and panel_kallsha_469='5ed922e8c9fc28a9014fcf3b89d2e36ac584790b4a7eca477abb510f78e02b0e'
      and panel_kallsha_469=encode(sha256(convert_to(substr(text,strpos(text,'# Jurist – rollpaket v0.1')),'UTF8')),'hex'))
  then raise exception '469: juristens källtext avviker från v0.1'; end if;
  foreach k in array array['licens_forbud','licens_saknas','licens_aterkallbar'] loop
    b:=zeus_panel_bedom_469(jsonb_build_array(f||jsonb_build_object('kategori',k)));
    if b->'utlosare' <> jsonb_build_array(k) or b->>'utfall'<>'VÄNTA' or b->>'kraver_jurist'<>'false'
    then raise exception '469: J6 utlöste fel beslut %',b; end if;
  end loop;
  b:=zeus_panel_bedom_469(jsonb_build_array(f||'{"kategori":"namnkontroll","objekt":"namn",
      "verifieringsgrad":"okänt","allvar":"risk","påstående":"TMview svarade inte."}'::jsonb));
  if b->>'utfall'<>'VÄNTA' or b->'utlosare'<>'[]' then raise exception '469: J1 %',b; end if;
  b:=zeus_panel_bedom_469(jsonb_build_array(f||'{"kategori":"policy","objekt":"personuppgift_uppladdning",
      "påstående":"Formulär utan integritetssida.","beläggtyp":"frånvaro",
      "belägg":{"url":"https://exempel.test/integritet","statuskod":404}}'::jsonb));
  if b->>'utfall'<>'ÄNDRA' or b->'utlosare'<>'[]' then raise exception '469: J3 %',b; end if;
end $jurist$;
