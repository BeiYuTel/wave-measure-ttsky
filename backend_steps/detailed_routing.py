"""Detailed routing followed by routed-parasitic DRV closure."""

import os

from librelane.steps.common_variables import rsz_variables
from librelane.steps.openroad import DetailedRouting
from librelane.steps.step import Step


@Step.factory.register()
class DetailedRoutingDRVClosure(DetailedRouting):
    """Run DRT, RCX, targeted resizer repairs, and final DRT in one process."""

    id = "Backend.DetailedRoutingDRVClosure"
    name = "Detailed Routing with Routed-Parasitic DRV Closure"
    config_vars = DetailedRouting.config_vars + rsz_variables

    def get_script_path(self):
        return os.path.join(os.path.dirname(__file__), "detailed_routing_drv.tcl")
