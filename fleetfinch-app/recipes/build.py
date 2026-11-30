import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import plistlib
import shutil
import tempfile

import tools

BUNDLED = os.path.normpath(os.path.join(HERE, "..", "app", "Resources", "Patches"))
FLAGS = ("--check", "--fresh")
USAGE = (
  "usage: build.py [--check] [--fresh] [NAME ...]\n"
  "  Makes the files of the bundled upgrades again from their recipes and puts them in\n"
  "  app/Resources/Patches. With --check nothing is written: it says whether what is\n"
  "  there is what the recipes make, and exits with 1 if it is not. With --fresh the\n"
  "  recipes named, or all of them, are built again from their sources instead of taken\n"
  "  from what ~/.fleetfinch/build/stages kept of an earlier build."
)


def listing(folder):
  found = {}
  for base, _, names in os.walk(folder):
    for name in names:
      path = os.path.join(base, name)
      found[os.path.relpath(path, folder)] = tools.digest(path)
  return found


def main(arguments):
  flags = [each for each in arguments if each.startswith("-")]
  names = [each for each in arguments if not each.startswith("-")]
  every = tools.recipe_names()
  if any(flag not in FLAGS for flag in flags) or any(name not in every for name in names):
    print(USAGE)
    print("recipes: " + ", ".join(every))
    return 2
  check = "--check" in flags
  if "--fresh" in flags:
    tools.FRESH = set(names or every)
  with open(os.path.join(BUNDLED, "Patches.plist"), "rb") as handle:
    index = plistlib.load(handle)["patches"]
  if names:
    unlisted = [name for name in names if name not in index]
  else:
    unlisted = sorted(set(index) ^ set(every))
  differs = False
  if unlisted:
    print("Patches.plist lists " + ", ".join(index) + "; the recipes are " + ", ".join(every))
  with tempfile.TemporaryDirectory() as scratch:
    for name in names or every:
      print(name)
      made = os.path.join(scratch, name)
      os.makedirs(made)
      tools.load(name).build(made, os.path.join(HERE, name))
      target = os.path.join(BUNDLED, name)
      new, old = listing(made), listing(target)
      changed = sorted(path for path in set(new) | set(old) if new.get(path) != old.get(path))
      for path in changed:
        state = "new" if path not in old else "gone" if path not in new else "different"
        print("  " + state + ": " + path)
      if not changed:
        print("  the " + str(len(new)) + " files in app/Resources/Patches are what the recipe makes")
      elif check:
        differs = True
      else:
        shutil.rmtree(target, ignore_errors=True)
        shutil.copytree(made, target)
        print("  wrote " + str(len(new)) + " files to app/Resources/Patches/" + name)
  return 1 if unlisted or (check and differs) else 0


if __name__ == "__main__":
  sys.exit(main(sys.argv[1:]))
