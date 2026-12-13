#!/usr/bin/env python3
"""Write the `moved` blocks that upgrade terraform-aws-api-gateway 1.x state to 2.0.0.

2.0.0 keys stages, WAF associations, custom domains and base path mappings by name instead of by
position. Terraform cannot work that out on its own, and without these blocks it destroys and recreates
those resources. For a custom domain that is an outage, and usually a new DNS target. For a WAF
association it leaves the stage without WAF for a while.

Upgrades to 2.0.0 are supported from 1.6.0 only: upgrade to 1.6.0 and apply first. Usage, with the 1.6.0 state
(before or after switching the module to 2.0.0):

    terraform state pull | python3 upgrade-to-2.0.py --from 1.6.0 > moved-2.0.tf     # Terraform
    terragrunt state pull | python3 upgrade-to-2.0.py --from 1.6.0 > moved-2.0.tf    # Terragrunt unit

Put the file next to the module call (for Terragrunt, next to terragrunt.hcl), run `terraform plan`, and
check that nothing is destroyed except deployments. `terraform show -json` output works too. Use
--module to pick one module call when the state has several, for example --module module.api.
The file can be deleted after the upgrade has been applied.

Python 3.8+ standard library only.
"""

import argparse
import json
import sys

DOMAIN_TYPES = ("regional_acm", "regional_iam", "edge_acm", "edge_iam")
MAPPING_TYPES = ("existing",) + DOMAIN_TYPES


def instances_from_raw_state(state):
    """Yield (module_address, type, name, index_key, attributes) from `terraform state pull` output."""
    for res in state.get("resources", []):
        if res.get("mode") != "managed":
            continue
        for inst in res.get("instances", []):
            yield res.get("module", ""), res["type"], res["name"], inst.get("index_key"), inst.get("attributes", {})


def instances_from_show_json(show):
    """Yield the same tuples from `terraform show -json` output."""
    def walk(module):
        for res in module.get("resources", []):
            if res.get("mode") != "managed":
                continue
            yield module.get("address", ""), res["type"], res["name"], res.get("index"), res.get("values", {})
        for child in module.get("child_modules", []):
            yield from walk(child)

    root = show.get("values", {}).get("root_module", {})
    yield from walk(root)


def hcl_key(key):
    if isinstance(key, int):
        return f"[{key}]"
    escaped = str(key).replace("\\", "\\\\").replace('"', '\\"').replace("${", "$${").replace("%{", "%%{")
    return f'["{escaped}"]'


def address(module, rtype, name, key):
    prefix = f"{module}." if module else ""
    return f"{prefix}{rtype}.{name}{hcl_key(key)}"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("state", nargs="?", help="state JSON file (default: read from stdin)")
    parser.add_argument("--module", help="only this module call, for example module.api (default: every 1.x module call found)")
    parser.add_argument("--from", dest="from_version", required=True, choices=["1.6.0"],
                        help="the module version this state was last applied with; only 1.6.0 is supported")
    args = parser.parse_args()

    raw = open(args.state).read() if args.state else sys.stdin.read()
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as err:
        sys.exit(f"error: the input is not JSON ({err}). Pipe `terraform state pull` into this script.")

    rows = list(instances_from_show_json(data) if "values" in data else instances_from_raw_state(data))

    # Group by module call. A 1.x module call has aws_api_gateway_rest_api.this and stages keyed by number.
    modules = {}
    for module, rtype, name, key, attrs in rows:
        modules.setdefault(module, []).append((rtype, name, key, attrs))

    selected = []
    for module, items in modules.items():
        if args.module is not None and module != args.module:
            continue
        has_api = any(t == "aws_api_gateway_rest_api" and n == "this" for t, n, _, _ in items)
        numbered_stages = any(t == "aws_api_gateway_stage" and n == "this" and isinstance(k, int) for t, n, k, _ in items)
        if has_api and numbered_stages:
            selected.append(module)

    # A state older than 1.3.0 keys method settings by position. Upgrades from it are not supported.
    for module in selected:
        if any(t == "aws_api_gateway_method_settings" and isinstance(k, int) for t, n, k, _ in modules[module]):
            sys.exit(f"error: {module or 'the root module'} has method settings keyed by number, so its state is older than 1.3.0. "
                     "Upgrades to 2.0.0 are supported from 1.6.0 only: upgrade to 1.6.0 and apply, then run this again.")

    if not selected:
        where = f" in {args.module}" if args.module else ""
        sys.exit(f"error: found no 1.x terraform-aws-api-gateway module call{where} (a REST API with stages keyed by number). "
                 "Nothing to move, or the state was already upgraded.")

    out = ["# Generated by upgrade-to-2.0.py: state moves for terraform-aws-api-gateway 2.0.0.",
           "# Delete this file after the upgrade has been applied.", ""]
    warnings = []

    for module in sorted(selected):
        items = modules[module]
        stage_by_index = {k: a.get("stage_name") for t, n, k, a in items if t == "aws_api_gateway_stage" and n == "this" and isinstance(k, int)}
        label = module or "(root module)"
        out.append(f"# {label}: stages " + ", ".join(f"{name} (was [{i}])" for i, name in sorted(stage_by_index.items())))
        moves = []

        for rtype, name, key, attrs in sorted(items, key=lambda x: (x[0], x[1], str(x[2]))):
            new = None
            if rtype == "aws_api_gateway_stage" and name == "this" and isinstance(key, int):
                new = ("aws_api_gateway_stage", "this", attrs.get("stage_name"))
            elif rtype == "aws_wafv2_web_acl_association" and name == "this" and isinstance(key, int):
                stage = stage_by_index.get(key)
                if stage is None:
                    warnings.append(f"{address(module, rtype, name, key)}: no stage at index {key}; it will be replaced.")
                    continue
                new = (rtype, "this", stage)
            elif rtype == "aws_api_gateway_domain_name" and name in DOMAIN_TYPES and isinstance(key, int):
                new = (rtype, "this", attrs.get("domain_name"))
                if name == "regional_iam":
                    warnings.append(f"{attrs.get('domain_name')}: a REGIONAL domain with an IAM certificate. AWS refuses these, so it should not exist; check it.")
            elif rtype == "aws_api_gateway_base_path_mapping" and name in MAPPING_TYPES and isinstance(key, int):
                base_path = (attrs.get("base_path") or "").strip("/")
                if base_path == "(none)":
                    base_path = ""
                new = (rtype, "this", f"{attrs.get('domain_name')}/{base_path}")
            elif rtype == "aws_api_gateway_method_settings" and name == "this" and isinstance(key, str):
                wanted = f"{attrs.get('stage_name')} {(attrs.get('method_path') or '').lstrip('/')}"
                if wanted != key:
                    new = (rtype, "this", wanted)

            if new is not None:
                if new[2] is None:
                    warnings.append(f"{address(module, rtype, name, key)}: the state has no name to key it by; it will be replaced.")
                    continue
                moves.append((address(module, rtype, name, key), address(module, *new)))

        for src, dst in moves:
            out += ["moved {", f"  from = {src}", f"  to   = {dst}", "}", ""]
        if not moves:
            out += ["# nothing to move", ""]

        # 1.x kept one copy of the resource policy per stage. 2.0.0 keeps copy [0] and forgets the others
        # (destroying one would delete the API's only policy). Terraform cannot forget them in the same apply
        # that replaces deployments when other resources recorded a dependency on the policy (1.5.x and 1.6.x
        # state): the plan works, but the apply fails with "Error: Cycle". Remove them from the state first.
        extra = sorted(k for t, n, k, _ in items if t == "aws_api_gateway_rest_api_policy" and n == "this" and isinstance(k, int) and k > 0)
        if extra:
            commands = [f"terraform state rm '{address(module, 'aws_api_gateway_rest_api_policy', 'this', k)}'" for k in extra]
            out.append("# Before the first plan with 2.0.0, remove the extra copies of the resource policy from the state")
            out.append("# (this changes nothing in AWS; use `terragrunt state rm` under Terragrunt):")
            out += [f"#   {c}" for c in commands]
            out.append("")
            warnings.append("run these first (they only change the state):\n    " + "\n    ".join(commands))

    out.append("# Not moved on purpose: deployments. 2.0.0 has one deployment for all stages; it keeps [0], and the")
    out.append("# other 1.x deployments are destroyed after the stages have moved to it. The module itself moves the")
    out.append("# resource policy and the access log group, and forgets the region's account setting without destroying it.")
    sys.stdout.write("\n".join(out) + "\n")
    for w in warnings:
        print(f"warning: {w}", file=sys.stderr)


if __name__ == "__main__":
    main()
