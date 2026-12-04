"""Strict electrical signoff checks omitted by the stock LibreLane flow."""

from typing import Tuple

from librelane.logging import info
from librelane.steps.checker import MaxSlewViolations
from librelane.steps.step import DeferredStepError, MetricsUpdate, State, Step, ViewsUpdate


@Step.factory.register()
class StrictMaxSlewAndFanoutViolations(MaxSlewViolations):
    """Check max slew normally and require zero fanout violations in every corner."""

    id = "Backend.StrictMaxSlewAndFanoutViolations"
    name = "Strict Max Slew and Max Fanout Checker"

    def run(self, state_in: State, **kwargs) -> Tuple[ViewsUpdate, MetricsUpdate]:
        result = super().run(state_in, **kwargs)
        corners = self.config.get("STA_CORNERS") or []
        if not corners:
            raise DeferredStepError("STA_CORNERS is empty; fanout signoff is incomplete")

        missing = []
        violating = []
        for corner in corners:
            key = f"design__max_fanout_violation__count__corner:{corner}"
            if key not in state_in.metrics:
                missing.append(corner)
            elif state_in.metrics[key] != 0:
                violating.append(f"{corner}={state_in.metrics[key]}")

        if missing or violating:
            details = []
            if missing:
                details.append("missing fanout metrics: " + ", ".join(missing))
            if violating:
                details.append("fanout violations: " + ", ".join(violating))
            message = "; ".join(details)
            self.err(message)
            raise DeferredStepError(message)

        info(f"Max fanout clear in all {len(corners)} STA corners")
        return result
