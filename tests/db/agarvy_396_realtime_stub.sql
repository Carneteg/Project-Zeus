-- Testdubbel för det externa Realtime-schemat. Endast i kastbar testdatabas.
create schema realtime;
create table realtime.messages (
  topic text not null, extension text not null, event text not null, payload jsonb, private boolean not null
);
alter table realtime.messages enable row level security;
grant usage on schema realtime to authenticated;
grant select, insert on realtime.messages to authenticated;
create function realtime.topic() returns text language sql stable as $$
  select nullif(current_setting('realtime.topic', true),'')
$$;
create function realtime.send(payload jsonb, event text, topic text, private boolean) returns void
language plpgsql set search_path = '' as $$
begin
  if current_setting('fixture.realtime_nere',true) = 'ja' then
    raise exception 'Realtime-testdubbeln är nere';
  end if;
  insert into realtime.messages(topic,extension,event,payload,private)
    values ($3,'broadcast',$2,$1,$4);
end $$;
revoke all on function realtime.send(jsonb,text,text,boolean) from public;
