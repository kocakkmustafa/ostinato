"""Shared shapes for the bass course drafts."""


def L(tr, en, goal_tr, goal_en, how_tr, how_en, bars, start, target, check="s", chords="", meter=4, feel="straight"):
    return {
        "title": (tr, en), "goal": (goal_tr, goal_en), "how": (how_tr, how_en),
        "bars": bars, "start": start, "target": target, "check": check,
        "chords": chords, "meter": meter, "feel": feel,
    }


def M(tr, en, lessons):
    return {"title": (tr, en), "lessons": lessons}
