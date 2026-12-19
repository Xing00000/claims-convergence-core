"""Compose authenticated inbound and outbound adapters from one contract graph."""

from pathlib import Path

ROUTES = {
    "applications": ("catalog.offer",),
    "underwriting": ("applications.submitted", "endorsements.proposed"),
    "billing": ("underwriting.ruling",),
    "policy_admin": (
        "applications.submitted",
        "underwriting.ruling",
        "billing.premium",
        "endorsements.approved",
        "underwriting.amended",
        "catalog.offer",
    ),
    "endorsements": ("policy_admin.term", "underwriting.amended"),
    "claim": ("policy_admin.term", "finance.recovered"),
    "finance": ("claim.adjustment", "claim.principal"),
    "reinsurance": ("policy_admin.term", "finance.paid", "claim.request"),
}
OWNERS = set(ROUTES) | {item.split(".")[0] for links in ROUTES.values() for item in links}


# Narrow local queues. Reviewers can see the exact proposed change, not every
# submission, and applications can retrieve the signed options.
READ_PORTS = {
    "applications": ("catalog", "offer", "applications_service"),
    "underwriting": ("applications", "submitted", "underwriting_service"),
    "endorsements": ("policy_admin", "term", "endorsements_service"),
}


def ports(name):
    if name not in OWNERS:
        return ""
    inbound = ROUTES.get(name, ())
    template = (Path(__file__).parent / "domains/events.sql").read_text()
    commands = [template.replace("@owner", name).replace("@links", ",".join(map(repr, inbound)))]
    grants = []
    for dest, links in ROUTES.items():
        for src in sorted({link.split(".")[0] for link in links}):
            if name not in (dest, src):
                continue
            role = f"relay_{src}_{dest}"
            if name == dest:
                grant = f"execute on function {dest}.deliver(text,text,uuid,integer,uuid,jsonb)"
            else:
                topics = ",".join(
                    repr(item.split(".")[1]) for item in links if item.startswith(src + ".")
                )
                projection = "body"
                if src == "policy_admin" and dest == "claim":
                    projection = "body-'options'-'programs'"
                elif src == "policy_admin" and dest == "reinsurance":
                    projection = "jsonb_build_object('effective_on',body->'effective_on','valid_until',body->'valid_until','status',body->'status')"
                elif src == "policy_admin" and dest == "endorsements":
                    projection = "body-'schedule'-'application_id'"
                commands.append(f"""create view {src}.to_{dest} as select topic,object_id,revision,event_id,
                    {projection} as body from {src}.outbox where topic in ({topics});""")
                grant = f"select on {src}.to_{dest}"
            grants.append(f"""if to_regrole('{role}') is not null then
             grant usage on schema {name} to {role};
             grant {grant} to {role}; end if;""")
    commands.append("do $routes$ begin\n" + "\n".join(grants) + "\nend; $routes$;")
    if name in READ_PORTS:
        source, topic, login = READ_PORTS[name]
        commands.append(f"""create view {name}.deductible_menu as
         select object_id,revision,body->'options' as options,body->'programs' as programs,
                body->'choices' as choices,body->'state' as publication
          from {name}.inbox_v1 where origin='{source}' and topic='{topic}';
         do $read$ begin if to_regrole('{login}') is not null then
           grant select on {name}.deductible_menu to {login};
         end if; end; $read$;""")
    if name == "underwriting":
        commands.append("""create view underwriting.deductible_reviews as
          select object_id,body from underwriting.inbox_v1
           where origin='endorsements' and topic='proposed';
         do $read$ begin if to_regrole('underwriting_reviewer') is not null then
            grant select on underwriting.deductible_reviews to underwriting_reviewer;
         end if; end; $read$;""")
    if name == "reinsurance":
        commands.append(
            "do $read$ begin if to_regrole('reinsurance_service') is not null then grant select on reinsurance.inbox_v1 to reinsurance_service; end if; end; $read$;"
        )
    return "\n".join(commands)
