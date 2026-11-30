import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import importlib.util
import plistlib
import shutil
import tempfile

import tools

BUNDLED = os.path.normpath(os.path.join(HERE, "..", "app", "Resources", "Patches"))
USAGE = (
  "usage: build.py [--check] [NAME ...]\n"
  "  Makes the files of the bundled upgrades again from their recipes and puts them in\n"
  "  app/Resources/Patches. With --check nothing is written: it says whether what is\n"
  "  there is what the recipes make, and exits with 1 if it is not."
)


def recipes():
  return sorted(
    name for name in os.listdir(HERE) if os.path.isfile(os.path.join(HERE, name, "recipe.py"))
  )


def load(name):
  spec = importlib.util.spec_from_file_location("recipe", os.path.join(HERE, name, "recipe.py"))
  module = importlib.util.module_from_spec(spec)
  spec.loader.exec_module(module)
  return module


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
  every = recipes()
  if any(flag != "--check" for flag in flags) or any(name not in every for name in names):
    print(USAGE)
    print("recipes: " + ", ".join(every))
    return 2
  check = "--check" in flags
  with open(os.path.join(BUNDLED, "Patches.plist"), "rb") as handle:
    index = plistlib.load(handle)["patches"]
  unlisted = sorted(index) != every
  differs = False
  if unlisted:
    print("Patches.plist lists " + ", ".join(index) + "; the recipes are " + ", ".join(every))
  with tempfile.TemporaryDirectory() as scratch:
    for name in names or every:
      print(name)
      made = os.path.join(scratch, name)
      os.makedirs(made)
      load(name).build(made, os.path.join(HERE, name))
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
