from hashlib import sha256
def replay23(archive, fetch, execute):
    blobs = []
    for key in ('engine_hash', 'rule_hash', 'input_hash'):
        data = fetch(archive[key])
        if data is None or sha256(data).hexdigest() != archive[key]:
            return 'UNAVAILABLE', None
        blobs.append(data)
    actual = sha256(execute(*blobs)).hexdigest()
    return ('MATCH' if actual == archive['output_hash'] else 'MISMATCH'), actual
