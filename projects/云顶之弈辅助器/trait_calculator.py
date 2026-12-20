"""云顶之弈 S19 羁绊统计与拼多多组合计算器。"""

from __future__ import annotations

import argparse
import json
from itertools import combinations
from pathlib import Path

DEFAULT_DATA_PATH = Path(__file__).resolve().parent / "data" / "s19_data.json"


def load_s19_data(data_path: Path = DEFAULT_DATA_PATH) -> tuple[dict, dict, dict]:
    """加载 S19 静态数据，返回 (traits_info, heroes, hero_by_name)。"""
    with data_path.open("r", encoding="utf-8") as f:
        data = json.load(f)

    races = {r["raceId"]: r for r in data["races19"]}
    jobs = {j["jobId"]: j for j in data["jobs19"]}

    traits_info: dict[str, dict] = {}
    for r in data["races19"]:
        lvs = [lv["level"] for lv in r.get("level", []) if lv.get("level")]
        traits_info[f"r_{r['raceId']}"] = {
            "name": r["name"],
            "min": min(lvs) if lvs else 99,
            "unique": len(r.get("heros", [])) <= 1,
        }
    for j in data["jobs19"]:
        lvs = [lv["level"] for lv in j.get("level", []) if lv.get("level")]
        traits_info[f"j_{j['jobId']}"] = {
            "name": j["name"],
            "min": min(lvs) if lvs else 99,
            "unique": len(j.get("heros", [])) <= 1,
        }

    heroes: list[dict] = []
    hero_by_name: dict[str, dict] = {}
    for h in data["heros19"]:
        name = h.get("displayName") or h.get("name")
        if name == "阿卡丽":
            r_names = [
                races[int(x)]["name"]
                for x in str(h.get("raceIds", "")).split(",")
                if x and int(x) in races
            ]
            name = f"阿卡丽({r_names[0]})"

        t_ids = [
            f"r_{int(x)}"
            for x in str(h.get("raceIds", "")).split(",")
            if x and int(x) in races
        ] + [
            f"j_{int(x)}"
            for x in str(h.get("jobIds", "")).split(",")
            if x and int(x) in jobs
        ]
        obj = {
            "id": h["chessId"],
            "name": name,
            "price": h["price"],
            "role": h.get("role", ""),
            "traits": t_ids,
            "non_unique_traits": [t for t in t_ids if not traits_info[t]["unique"]],
            "unlock": h.get("unlockDesc", ""),
        }
        heroes.append(obj)
        hero_by_name[name] = obj

    return traits_info, heroes, hero_by_name


def eval_team(team: list[dict], traits_info: dict) -> tuple[list[str], list[str]]:
    """计算给定阵容激活的非单人羁绊与单人羁绊列表。"""
    counts: dict[str, int] = {}
    for hero in team:
        for t in hero["traits"]:
            counts[t] = counts.get(t, 0) + 1

    active_non_unique: list[str] = []
    active_unique: list[str] = []
    for t, c in counts.items():
        info = traits_info[t]
        if c >= info["min"]:
            label = f"{info['name']}({c})"
            if info["unique"]:
                active_unique.append(label)
            else:
                active_non_unique.append(label)
    return active_non_unique, active_unique


def search_lineups(
    traits_info: dict,
    heroes: list[dict],
    hero_by_name: dict,
    fixed_names: list[str],
    pop: int = 9,
    target_traits: int = 9,
    min_45_tanks: int = 1,
    include_unlockable: bool = False,
    top_k: int = 5,
) -> list[tuple]:
    """在固定核心的基础上，穷举满足目标非单人羁绊数与坦克数量的最佳阵容。"""
    pool = [
        h for h in heroes
        if h["price"] <= 5 and (include_unlockable or not h["unlock"])
    ]
    tanks_45 = {
        h["name"] for h in pool if h["price"] in (4, 5) and "坦克" in h["role"]
    }

    fixed = [hero_by_name[n] for n in fixed_names]
    need = pop - len(fixed)
    if need < 0:
        raise ValueError(f"固定弈子数量({len(fixed)})超过目标人口({pop})")

    fixed_set = set(fixed_names)
    smart_pool = [
        h for h in pool
        if h["name"] not in fixed_set
        and (
            len(h["non_unique_traits"]) >= 2
            or h["name"] in tanks_45
            or any(traits_info[t]["min"] == 1 and not traits_info[t]["unique"] for t in h["traits"])
        )
    ]

    results: list[tuple] = []
    for comb in combinations(smart_pool, need):
        team = fixed + list(comb)
        t_names = {h["name"] for h in team}
        tank_count = len(t_names & tanks_45)
        if tank_count < min_45_tanks:
            continue
        non_u, uniq = eval_team(team, traits_info)
        if len(non_u) >= target_traits:
            cost_sum = sum(h["price"] for h in team)
            has_vi = 1 if "蔚" in t_names else 0
            results.append((len(non_u), tank_count, has_vi, cost_sum, [h["name"] for h in team], non_u, uniq))

    results.sort(reverse=True)
    return results[:top_k]


def main() -> None:
    parser = argparse.ArgumentParser(description="云顶之弈 S19 羁绊计算器")
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA_PATH, help="s19_data.json 路径")
    parser.add_argument("--eval", type=str, default="", help="逗号分隔弈子名，仅评估该阵容羁绊")
    parser.add_argument("--core", type=str, default="", help="逗号分隔固定核心弈子名")
    parser.add_argument("--pop", type=int, default=9, help="目标人口数")
    parser.add_argument("--target-traits", type=int, default=9, help="目标非单人羁绊数")
    parser.add_argument("--min-45-tanks", type=int, default=1, help="最少 4/5 费坦克数量")
    parser.add_argument("--include-unlockable", action="store_true", help="是否包含需前置解锁的弈子")
    parser.add_argument("--top", type=int, default=5, help="每组输出前 K 个推荐")
    args = parser.parse_args()

    traits_info, heroes, hero_by_name = load_s19_data(args.data)

    if args.eval:
        names = [n.strip() for n in args.eval.split(",") if n.strip()]
        team = [hero_by_name[n] for n in names]
        non_u, uniq = eval_team(team, traits_info)
        print(f"阵容({len(team)}人口): {names}")
        print(f"非单人羁绊({len(non_u)}): {non_u}")
        print(f"单人羁绊({len(uniq)}): {uniq}")
        return

    if args.core:
        groups = [[n.strip() for n in args.core.split(",") if n.strip()]]
    else:
        groups = [
            ["贾克斯", "泽丽", "卢锡安", "加里奥"],
            ["贾克斯", "泽丽", "卢锡安", "巴德"],
            ["贾克斯", "泽丽", "巴德", "加里奥"],
        ]

    for fixed_names in groups:
        print(f"\n=== 固定核心: {fixed_names} | 人口={args.pop} | 目标非单人羁绊>={args.target_traits} | 最少4/5费坦克={args.min_45_tanks} ===")
        rows = search_lineups(
            traits_info=traits_info,
            heroes=heroes,
            hero_by_name=hero_by_name,
            fixed_names=fixed_names,
            pop=args.pop,
            target_traits=args.target_traits,
            min_45_tanks=args.min_45_tanks,
            include_unlockable=args.include_unlockable,
            top_k=args.top,
        )
        if not rows:
            print("  无满足条件的组合")
            continue
        for cnt, tanks, vi, cost, names, non_u, uniq in rows:
            print(f"  [非单人={cnt} | 4/5坦克={tanks} | 费用={cost}] {names}")
            print(f"    非单人羁绊: {non_u}")
            if uniq:
                print(f"    单人羁绊: {uniq}")


if __name__ == "__main__":
    main()
