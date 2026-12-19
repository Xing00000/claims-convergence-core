# From the repository root: awk -f build_pg18.awk claims --capabilities loss
# Text assembly only. SQL owns the schema, grants, routes and business rules.
function fail(message) {
    print "build_pg18: " message > "/dev/stderr"
    exit 2
}

# Each file has independent, non-nesting conditionals. Includes can select
# their own branches. Only repository files supply substitutions and paths.
function render(path,    row,status,part,n,j,active,branch) {
    if (opened[path]) fail("recursive include " path)
    opened[path] = 1
    active = 1
    while ((status = (getline row < path)) > 0) {
        if (row ~ /^--@/) {
            n = split(row,part)
            if (part[1] == "--@if") {
                if (branch || n < 2) fail("invalid condition in " path)
                branch = 1
                for (j=2; j<=n; j++) {
                    if (!(part[j] in domains || part[j] in options || part[j] == "claim"))
                        fail("unknown condition " part[j])
                    if (part[j] != owner && !enabled[part[j]]) active = 0
                }
            } else if (part[1] == "--@else" && branch == 1) {
                branch = 2
                active = !active
            } else if (part[1] == "--@end" && branch) {
                branch = 0
                active = 1
            } else if (part[1] == "--@include" && n == 2) {
                if (active) render(part[2])
            } else if (part[1] == "--@links") {
                if (active) links = part[2]
            } else fail("bad directive in " path ": " row)
            continue
        }
        if (!active) continue
        gsub(/@owner/,owner,row)
        gsub(/@links/,links,row)
        gsub(/@capabilities/,selected,row)
        if (owner == "catalog" && (path == "domains/models.sql" || path == "domains/deductible_options.sql"))
            gsub(/(product|liability|evidence|claim)\./,"catalog.",row)
        print row
    }
    if (status < 0 || branch) fail("unreadable or incomplete SQL: " path)
    close(path)
    delete opened[path]
}

BEGIN {
    count = split("claims applications underwriting billing endorsements reinsurance membership mutual notary catalog directory policy_admin documents clinical registry finance",names)
    for (i=1; i<=count; i++) domains[names[i]] = 1
    count = split("benefit_checks loss medical payment_options reserves",names)
    for (i=1; i<=count; i++) options[names[i]] = 1
    for (i=1; i<ARGC; i++) {
        key = ARGV[i]
        if (key == "--capabilities" && !explicit && seen["claims"]) explicit = 1
        else if (explicit && key in options) enabled[key] = 1
        else if (!explicit && key in domains && !seen[key]++) profiles[++total] = key
        else fail("unknown, duplicate or misplaced argument: " key)
    }
    if (!total) fail("specify one or more domains")
    for (i=1; i<=count; i++) {
        key = names[i]
        if (!explicit) enabled[key] = 1
        if (enabled[key]) selected = selected (selected ? "," : "") "'" key "'"
    }
    for (i=1; i<=total; i++) {
        owner = profiles[i] == "claims" ? "claim" : profiles[i]
        links = ""
        render("install/" profiles[i] ".sql")
    }
    exit
}
