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
  foreach k in array array['individuell_ekonomi','individuell_juridik','individuell_halsa'] loop
    x := f || jsonb_build_object('objekt','radgivning','kategori',k);
    b := public.zeus_panel_bedom_469(jsonb_build_array(x,x));
    if b->'utlosare' <> jsonb_build_array(k) or b->>'utfall' <> 'VÄNTA'
      or b->'kraver_jurist' <> 'true' or b->'atgarder' <> '[]' then
      raise exception '469: en juridisk utlösare %', b;
    end if;
  end loop;
end $fyndprov$;
