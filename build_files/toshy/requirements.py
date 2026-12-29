#!/usr/bin/python3
"""Read the upstream installer's dependency list without executing its user setup."""
import ast
import sys
from pathlib import Path

tree = ast.parse(Path(sys.argv[1]).read_text())
assignments = [
    node for node in tree.body
    if isinstance(node, ast.Assign)
    and any(isinstance(target, ast.Name) and target.id == 'pip_pkgs' for target in node.targets)
]
if len(assignments) != 1:
    raise SystemExit('Cannot locate Toshy dependency list; review the upstream installer')
packages = ast.literal_eval(assignments[0].value)
if not isinstance(packages, list) or not packages or not all(isinstance(p, str) for p in packages):
    raise SystemExit('Unexpected Toshy dependency list')
print('\n'.join(['pillow', *packages]))
