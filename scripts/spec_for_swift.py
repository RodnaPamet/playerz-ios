#!/usr/bin/env python3
"""The server's OpenAPI spec, in the form swift-openapi-generator reads (#6).

The server writes "an X, or null" the way JSON Schema 2020-12 means it:

    {"oneOf": [{"$ref": "#/components/schemas/X"}, {"type": "null"}]}

swift-openapi-generator does not support the `null` schema. It warns
`Schema "null" is not supported ... skipping`, and the generated type leaves
the whole PROPERTY out. Decoding still succeeds, so nothing fails, and the app
can never read the value: `Me.landing.club`, `MyBooking.lesson`, the rating
beside a level, and 24 more.

What the generator does read, checked against the version this package pins:

    {"$ref": "#/components/schemas/X", "type": ["object", "null"]}   -> X?
    {"type": ["object", "null"], "properties": {...}}                -> Payload?

The second is exactly the server's meaning. The first is not: under 2020-12 a
`$ref` applies beside its siblings, so it would refuse null. That is why the
server keeps `oneOf` and the rewrite happens here, on the copy the generator
reads, and never on the server's spec.

Anything nullable this cannot rewrite stops `make regenerate` and CI, naming
the path, rather than being dropped from the client again without a word.

The server also marks the sets of values that grow over time with
`x-open-enum: true` (projectZ#633): sports, resource types, notification kinds.
The generator turns an `enum` into a frozen Swift enum, which fails the whole
response on a value this build has never seen. So for those the rewrite moves
`enum` to `x-known-values`, which the generator ignores: the client reads a
`String`, and the app's own lists of known values are tested against it (#34).

The server closes some objects with `additionalProperties: false`. The
generator turns that into `ensureNoAdditionalProperties` in the decoder, which
fails the whole response on a key this build does not know. For the answers
listed in TOLERANT_OPERATIONS that would break every installed build the day
the server adds a key: `GET /config` is about to carry an `assistant` flag
(projectZ#708), and a failed read falls back to every module on. So for every
schema their success answers reach, the rewrite drops `additionalProperties: false`
and the client ignores keys it does not know. The server's spec stays closed:
it still says exactly what it sends today.

Some keys are new on the server and required in its spec, but prod does not
send them until the server's change is deployed, and the app can ship first
(green PRs merge, TestFlight uploads). A required key the answer lacks fails
the whole decode, so for those listed in ABSENT_TOLERATED the rewrite drops
them from `required`: the client reads them as optional and treats absent as
empty. `AppConfig.assistant` (projectZ#708) is one: a Swift `Bool` would fail
every answer from an older server and the modules would fall back to
`.unknown`, so it is optional in the copy and the app decides what an absent
one means (playerz-ios#151: probe the old way). Remove an entry once prod has
sent the key for a release.

    python3 scripts/spec_for_swift.py <server spec> <out>
"""

import json
import sys

NULL = {"type": "null"}

# Operations whose answers must survive keys added on the server: every schema
# their responses reach, through any local `$ref`, accepts keys it does not list.
TOLERANT_OPERATIONS = {"getAppConfig"}

# Enums the client reads as open sets although the server's spec does not mark
# them `x-open-enum`: the same rewrite, applied by schema name. `VenueAmenity`
# says in its own description that more codes may come and a client should skip
# one it does not know (projectZ#667); as a frozen Swift enum, one new code would
# fail the whole venue page and every club card. Harmless once the server marks
# it too. A name missing from the spec (the server's main before projectZ#667,
# or a rename) is a warning, not a stop: there is nothing to rewrite then.
OPEN_ENUMS = {"VenueAmenity"}

# Required keys the client reads as optional, by the schema's JSON pointer:
# new on the server, and not sent by every server in use yet (projectZ#667,
# server #777; projectZ#708, server #797; projectZ#795, server #799). Without
# this a build that ships before the server is deployed fails every venue
# list, the venue page and the club page, every /config answer, or «Профил»'s
# whole `GET /me/stats`. A schema or key that is not in the spec
# is a warning: the server has not got it yet, or no longer requires it.
ABSENT_TOLERATED = {
    "/components/schemas/VenueSummary": {"timezone", "amenities", "hours"},
    "/components/schemas/VenueDetail": {"amenities", "hours"},
    "/components/schemas/ClubPublic/properties/venues/items": {"amenities", "hours"},
    "/components/schemas/AppConfig": {"assistant"},
    # The national place on «Профил» (projectZ#795, server #799).
    "/components/schemas/MyStats": {"national"},
}


def for_swift(spec):
    """A rewritten copy of `spec`; raises ValueError listing what it cannot rewrite."""
    schemas = spec.get("components", {}).get("schemas", {})
    unhandled = []

    def nullable_type(t):
        return [*t, "null"] if isinstance(t, list) else [t, "null"]

    def rewrite(node, path):
        if isinstance(node, list):
            return [rewrite(v, f"{path}[{i}]") for i, v in enumerate(node)]
        if not isinstance(node, dict):
            return node
        node = {k: rewrite(v, f"{path}/{k}") for k, v in node.items()}
        if (node.get("x-open-enum") is True or path in open_paths) and "enum" in node:
            node = {("x-known-values" if k == "enum" else k): v for k, v in node.items()}
        if path in ABSENT_TOLERATED and isinstance(node.get("required"), list):
            loosen = ABSENT_TOLERATED[path]
            relaxed.update((path, key) for key in loosen if key in node["required"])
            node = {**node, "required": [key for key in node["required"] if key not in loosen]}
        for key in ("oneOf", "anyOf"):
            members = node.get(key)
            if not isinstance(members, list) or NULL not in members:
                continue
            others = [m for m in members if m != NULL]
            rest = {k: v for k, v in node.items() if k != key}
            if len(others) != 1:
                unhandled.append(f"{path}: {key} of {len(others)} schemas and null")
                continue
            (other,) = others
            if set(other) == {"$ref"}:
                target = schemas.get(other["$ref"].rsplit("/", 1)[-1], {})
                node = {**rest, "$ref": other["$ref"], "type": nullable_type(target.get("type", "object"))}
            elif "type" in other and "$ref" not in other and not set(other) & set(rest):
                node = {**rest, **other, "type": nullable_type(other["type"])}
            else:
                unhandled.append(f"{path}: {key} of null and {json.dumps(other)[:80]}")
        return node

    open_paths = {f"/components/schemas/{name}" for name in OPEN_ENUMS}
    for name in sorted(OPEN_ENUMS):
        if "enum" not in schemas.get(name, {}):
            warn(f"OPEN_ENUMS: no enum schema {name!r} in the spec; nothing to rewrite")
    relaxed = set()
    out = rewrite(spec, "")
    for path, keys in sorted(ABSENT_TOLERATED.items()):
        for key in sorted(keys):
            if (path, key) not in relaxed:
                warn(f"ABSENT_TOLERATED: {path} does not require {key!r}; nothing to loosen")
    tolerate_unknown_keys(out, unhandled)
    if unhandled:
        raise ValueError("Schemas the Swift rewrite cannot handle:\n  " + "\n  ".join(unhandled))
    return out


def warn(message):
    print(f"spec_for_swift: {message}", file=sys.stderr)


def tolerate_unknown_keys(spec, unhandled):
    """Drop `additionalProperties: false` from what TOLERANT_OPERATIONS answer.

    Walks each operation's success (2xx) responses and everything they reference
    through a local `$ref` (`#/components/schemas/...`, `#/components/responses/...`,
    headers, anything in the document), transitively, and opens the objects in
    place. A `$ref` the walk cannot follow is reported, and so is an operation
    missing from the spec, so neither a moved response nor a renamed operationId
    can silently turn the rule off.
    """
    found = set()
    seen = set()

    def resolve(ref):
        """The node a local `#/...` JSON pointer names, or None."""
        if not ref.startswith("#/"):
            return None
        node = spec
        for part in ref[2:].split("/"):
            part = part.replace("~1", "/").replace("~0", "~")
            if isinstance(node, dict) and part in node:
                node = node[part]
            elif isinstance(node, list) and part.isdigit() and int(part) < len(node):
                node = node[int(part)]
            else:
                return None
        return node

    def walk(node, path):
        if isinstance(node, list):
            for i, v in enumerate(node):
                walk(v, f"{path}[{i}]")
            return
        if not isinstance(node, dict):
            return
        if node.get("additionalProperties") is False:
            del node["additionalProperties"]
        ref = node.get("$ref")
        if isinstance(ref, str) and ref not in seen:
            seen.add(ref)
            target = resolve(ref)
            if target is None:
                unhandled.append(f"{path}: TOLERANT_OPERATIONS cannot follow $ref {ref!r}")
            else:
                walk(target, ref)
        for k, v in node.items():
            walk(v, f"{path}/{k}")

    for item in spec.get("paths", {}).values():
        for op in item.values():
            if isinstance(op, dict) and op.get("operationId") in TOLERANT_OPERATIONS:
                found.add(op["operationId"])
                for status, response in op.get("responses", {}).items():
                    if str(status).startswith("2"):
                        walk(response, f"{op['operationId']}/responses/{status}")
    for missing in sorted(TOLERANT_OPERATIONS - found):
        unhandled.append(f"TOLERANT_OPERATIONS: no operation {missing!r} in the spec")


def main(argv):
    if len(argv) != 3:
        sys.exit(__doc__.strip().splitlines()[-1].strip())
    with open(argv[1], encoding="utf-8") as f:
        spec = json.load(f)
    try:
        rewritten = for_swift(spec)
    except ValueError as e:
        sys.exit(str(e))
    with open(argv[2], "w", encoding="utf-8") as f:
        json.dump(rewritten, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    main(sys.argv)
