begin;
create schema clinical;
set local search_path=clinical,pg_temp;
create table clinical.assessment_metrics (
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null,
 version_code text not null,
 metric_code text not null,
 primary key (instrument_scheme, instrument_code, version_code, metric_code),
 check (instrument_code ~ '^[^[:space:]](.*[^[:space:]])?$'),
 check (btrim(version_code) <> ''),
 check (btrim(metric_code) <> '')
);
create table clinical.metric_ids (
 object_id uuid primary key,
 instrument_scheme text not null check (instrument_scheme ~ '^[^[:space:]]+$'),
 instrument_code text not null,
 version_code text not null,
 metric_code text not null,
 unique(instrument_scheme, instrument_code,version_code,metric_code),
 foreign key(instrument_scheme, instrument_code,version_code,metric_code) references clinical.assessment_metrics
);
create view clinical.outgoing as
 select object_id, 1::bigint as revision,
   jsonb_build_object('instrument_scheme',instrument_scheme,'instrument',instrument_code,'version',version_code,'metric',metric_code) as payload
 from clinical.metric_ids;
--@include domains/shared/immutable.sql
--@include domains/shared/feed.sql
--@include domains/shared/history.sql
commit;
