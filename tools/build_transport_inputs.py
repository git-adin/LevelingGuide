"""Build the taxi subset from ForeverDB Data/Travel.lua."""
import argparse
import re
from pathlib import Path


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("travel", type=Path)
args = parser.parse_args()
source = args.travel.read_text(encoding="utf-8")
nodes = re.search(r"^  nodes = \{\n(.*?)^  \},", source, re.M | re.S)[1]
fields = {name: re.search(rf'^  {name} = "([^"]*)"', source, re.M)[1]
          for name in ("flights", "measured")}
output = Path(__file__).resolve().parents[1] / "LevelingGuide" / "TransportData.lua"
output.write_text(
    source.splitlines()[0] + "\n"
    "-- TaxiNodes and directed TaxiPath legs from the client. Flight times from Seen in Forever.\n"
    "local _, ns = ...\n"
    "ns.transportData = {\n"
    "  nodes = {\n" + nodes + "  },\n"
    + "".join(f'  {name} = "{value}",\n' for name, value in fields.items())
    + "}\n", encoding="utf-8", newline="\n"
)
