from pathlib import Path
import random
import unittest

from lupa.lua51 import LuaRuntime


GROUPS = Path(__file__).resolve().parents[2] / "mods/Microchip-Enemy-Unit-Alert/modules/groups.lua"


def original_groups(units):
    """Reference the original ID-ordered peer scan, including its breadth-first order."""
    ordered = sorted(units, key=lambda u: u["id"])
    groups, assigned = [], set()
    for seed in ordered:
        if seed["id"] in assigned:
            continue
        assigned.add(seed["id"])
        members = [seed]
        radius = 90 if seed["bomber"] else 30
        for member in members:
            if seed["structure"] or (member is not seed and not seed["bomber"]):
                break
            for other in ordered:
                if other["id"] in assigned or other["structure"] or other["blueprint"] != seed["blueprint"]:
                    continue
                dx = member["position"][0] - other["position"][0]
                dz = member["position"][2] - other["position"][2]
                if dx * dx + dz * dz <= radius * radius:
                    members.append(other)
                    assigned.add(other["id"])
        center = [0., 0., 0.]
        for m in members:
            for axis in range(3):
                center[axis] += m["position"][axis]
        groups.append((seed["id"], [m["id"] for m in members], sum(m["building"] for m in members),
                       [v / len(members) for v in center]))
    return groups


def unit(uid, x, z, kind="tank", bomber=False, structure=False, building=False):
    return dict(id=uid, blueprint=kind, position=[x, uid / 7, z], bomber=bomber,
                structure=structure, building=building)


class EnemyGroupsTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(GROUPS.read_text(encoding="utf-8-sig"))

    def compare(self, units):
        data = self.lua.table_from(units, recursive=True)
        groups = self.lua.globals().Build(data)
        actual = []
        for i in range(1, len(groups) + 1):
            g = groups[i]
            actual.append((g.seed.id, [g.members[j].id for j in range(1, len(g.members) + 1)],
                           g.building, [g.position[j] for j in (1, 2, 3)]))
        self.assertEqual(original_groups(units), actual)

    def test_boundaries_chains_buildings_and_cross_cell_order(self):
        # The second wingmate is found before the first in cell order, not in ID order.
        self.compare([
            unit(9, 180, 0, "wing", True), unit(3, -90, 0, "wing", True),
            unit(6, -180, 0, "wing", True), unit(1, 0, 0, "wing", True),
            unit(2, 90, 0, "wing", True, building=True), unit(7, 270.001, 0, "wing", True),
            unit(5, 0, 0, "wing", True, structure=True),
            unit(11, 30, 0, building=True), unit(10, 0, 0), unit(12, 60, 0),
            unit(13, 0, 30.001), unit(14, 0, -30), unit(15, 18, 24), unit(16, 29, 29),
        ])
        self.compare([])
        self.compare([unit(1, 0, 0, structure=True, building=True)])

    def test_random_layouts_match_the_original_scan(self):
        rng = random.Random(90030)
        for _ in range(75):
            units = []
            for i in range(rng.randrange(1, 100)):
                kind = rng.choice(("wing", "tank", "factory", "mixed"))
                bomber = kind == "wing" or (kind == "mixed" and rng.choice((True, False)))
                structure = kind == "factory" or (kind == "mixed" and rng.random() < .1)
                units.append(unit(i+1, rng.randrange(-200, 201), rng.randrange(-200, 201),
                                  kind, bomber, structure, rng.random() < .3))
            rng.shuffle(units)
            self.compare(units)

    def test_large_fleets_avoid_quadratic_peer_visits(self):
        # Count key reads (including the initial sort), independent of CPU speed.
        self.lua.execute("""
            for _, n in ipairs({500, 1000}) do
                for _, spacing in ipairs({0, 80, 200, 'split'}) do
                    for _, bomber in ipairs({true, false}) do
                        local units, reads = {}, 0
                        local mt = {__index = function(self, key)
                            if key == 'id' then reads=reads+1; return self.number end
                        end}
                        for i=1,n do
                            local x
                            if spacing == 'split' then x = i <= n/2 and 0 or 300 else x = i*spacing end
                            units[i]=setmetatable({number=i, blueprint='same', bomber=bomber,
                                structure=false, building=false, position={x,0,0}}, mt)
                        end
                        local groups = Build(units)
                        local packed = spacing == 0 or (bomber and spacing == 80)
                        local count = spacing == 'split' and 2 or (packed and 1 or n)
                        assert(table.getn(groups) == count)
                        assert(table.getn(groups[1].members) == n/count)
                        assert(reads < n*64, reads)
                    end
                end
            end
        """)


if __name__ == "__main__":
    unittest.main()
