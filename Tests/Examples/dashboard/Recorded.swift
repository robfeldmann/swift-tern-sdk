// Generated once from the TypeScript SDK 0.2.0 `dashboard` example's recording by a script kept
// outside this repository; each value is the document of one step of the scenario.

enum Recorded {
  /// The page at step `opening` (frame 2 of the recording): `main` and `dock`.
  static let openingMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"auth, notifications","tone":"pending","value":"2"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"pending","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"api"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"api-gateway","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v2.14.3"}]},{"k":"Deployed","v":"42m ago"},{"k":"Owner","v":"Platform"},{"k":"Throughput","v":[{"s":"mono","t":"1,840"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"112 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"46%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back api-gateway","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  static let openingDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}}
      ]}
    ]}
    """##

  /// The page at step `afterDown` (frame 4 of the recording): `main` and `dock`.
  static let afterDownMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"auth, notifications","tone":"pending","value":"2"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"pending","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"end":"main.services.detail.end","head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"pending","t":"Awaiting approval"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"5m ago"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]},
          {"id":"main.services.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"check","key":"end","keys":["a"],"size":"sm","text":"Approve v1.9.0","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let afterDownDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" approve v1.9.0   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}}
      ]}
    ]}
    """##

  /// The page at step `approveAsked` (frame 6 of the recording): `main` and `dock`.
  static let approveAskedMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"auth, notifications","tone":"pending","value":"2"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"pending","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"end":"main.services.detail.end","head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"pending","t":"Awaiting approval"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"5m ago"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]},
          {"id":"main.services.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"check","key":"end","keys":["a"],"size":"sm","text":"Approve v1.9.0","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let approveAskedDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.confirm","k":"card","p":{"end":"dock.confirm.end","head":"Ship auth v1.9.0 to production?","key":"confirm","tone":"accent"},"c":[
        {"id":"dock.confirm.q","k":"text","p":{"key":"q","spans":[{"s":"muted","t":"The rollout starts at once and cannot be paused."}]}},
        {"id":"dock.confirm.end","k":"row","p":{"gap":"sm","key":"end"},"c":[
          {"id":"dock.confirm.end.cancel","k":"button","p":{"actions":{"click":"click"},"key":"cancel","keys":["esc"],"text":"Cancel","variant":"quiet"}},
          {"id":"dock.confirm.end.go","k":"button","p":{"actions":{"click":"click"},"key":"go","keys":["enter"],"text":"Approve","variant":"primary"}}
        ]}
      ]},
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" approve v1.9.0   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}}
      ]}
    ]}
    """##

  /// The page at step `approved` (frame 7 of the recording): `main` and `dock`.
  static let approvedMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"success","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"just now"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  static let approvedDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"auth v1.9.0 approved and rolling out."}]}}
      ]}
    ]}
    """##

  /// The page at step `deploysTab` (frame 8 of the recording): `main` and `dock`.
  static let deploysTabMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"deploys","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.deploys","k":"row","p":{"align":"stretch","gap":"lg","key":"deploys"},"c":[
        {"id":"main.deploys.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.deploys.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Change","id":"change","priority":9},{"head":"Service","id":"service","priority":7},{"head":"Version","id":"version","mono":true,"priority":4},{"head":"Status","id":"status","priority":8},{"align":"end","head":"Took","id":"took","mono":true,"priority":5},{"align":"end","head":"Started","id":"at","mono":true,"priority":6}],"empty":"No deploys yet.","key":"table","rows":[{"cells":{"at":[{"s":"muted","t":"2m ago"}],"change":{"dot":"pending","text":"Batch push sends per region"},"service":"notifications","status":{"badge":{"text":"Awaiting approval","tone":"pending"}},"took":[{"s":"muted","t":"—"}],"version":"v5.0.0"},"id":"d-412"},{"cells":{"at":[{"s":"muted","t":"5m ago"}],"change":{"dot":"success","text":"Rotate session signing keys"},"service":"auth","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"5m 00s"}],"version":"v1.9.0"},"id":"d-411"},{"cells":{"at":[{"s":"muted","t":"42m ago"}],"change":{"dot":"success","text":"Raise the idle timeout to 75 s"},"service":"api-gateway","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"4m 12s"}],"version":"v2.14.3"},"id":"d-410"},{"cells":{"at":[{"s":"muted","t":"3h ago"}],"change":{"dot":"success","text":"Retry invoice writes on conflict"},"service":"billing-worker","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"6m 40s"}],"version":"v3.2.1"},"id":"d-409"},{"cells":{"at":[{"s":"muted","t":"5h ago"}],"change":{"dot":"error","text":"Move ledger writes to the queue"},"service":"billing-worker","status":{"badge":{"text":"Failed","tone":"error"}},"took":[{"s":"","t":"1m 35s"}],"version":"v3.2.0"},"id":"d-408"},{"cells":{"at":[{"s":"muted","t":"24h ago"}],"change":{"dot":"success","text":"Reindex on schema change"},"service":"search-indexer","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"10m 10s"}],"version":"v0.31.7"},"id":"d-407"}],"selectable":true,"selected":"d-412"}}
        ]},
        {"id":"main.deploys.detail","k":"card","p":{"end":"main.deploys.detail.end","head":"d-412","key":"detail","max":{"w":"56ch"},"meta":"notifications v5.0.0","min":{"w":"44ch"}},"c":[
          {"id":"main.deploys.detail.kv","k":"kv","p":{"items":[{"k":"Change","v":"Batch push sends per region"},{"k":"Status","v":[{"s":"pending","t":"Awaiting approval"}]},{"k":"Version","v":[{"s":"code","t":"v5.0.0"}]},{"k":"Author","v":"ken"},{"k":"Started","v":"2m ago"},{"k":"Took","v":[{"s":"mono","t":"—"}]}],"key":"kv"}},
          {"id":"main.deploys.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"check","key":"end","keys":["a"],"size":"sm","text":"Approve v5.0.0","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let deploysTabDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" approve v5.0.0   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"auth v1.9.0 approved and rolling out."}]}}
      ]}
    ]}
    """##

  /// The page at step `incidentsTab` (frame 9 of the recording): `main` and `dock`.
  static let incidentsTabMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"incidents","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.incidents","k":"row","p":{"align":"stretch","gap":"lg","key":"incidents"},"c":[
        {"id":"main.incidents.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.incidents.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Incident","id":"title","priority":9},{"head":"Service","id":"service","priority":7},{"head":"Severity","id":"severity","priority":8},{"head":"Status","id":"status","priority":5},{"align":"end","head":"Opened","id":"opened","mono":true,"priority":6}],"empty":"No open incidents. Every service is serving traffic.","key":"table","rows":[{"cells":{"opened":[{"s":"muted","t":"38m ago"}],"service":"billing-worker","severity":{"badge":{"text":"SEV2","tone":"warning"}},"status":"Open","title":{"dot":"warning","text":"p95 above 900 ms on invoice writes"}},"id":"inc-88"},{"cells":{"opened":[{"s":"muted","t":"2h ago"}],"service":"notifications","severity":{"badge":{"text":"SEV3","tone":"info"}},"status":[{"s":"muted","t":"Acknowledged"}],"title":{"dot":"info","text":"Push delivery lag in ap-south-1"}},"id":"inc-87"}],"selectable":true,"selected":"inc-88"}}
        ]},
        {"id":"main.incidents.detail","k":"card","p":{"end":"main.incidents.detail.end","head":"inc-88","key":"detail","max":{"w":"56ch"},"meta":"billing-worker","min":{"w":"44ch"}},"c":[
          {"id":"main.incidents.detail.kv","k":"kv","p":{"items":[{"k":"Incident","v":"p95 above 900 ms on invoice writes"},{"k":"Severity","v":[{"s":"warning","t":"SEV2"}]},{"k":"Status","v":[{"s":"pending","t":"Open"}]},{"k":"Opened","v":"38m ago"},{"k":"Owner","v":"Payments"},{"k":"Service p95","v":[{"s":"mono","t":"940 ms"}]}],"key":"kv"}},
          {"id":"main.incidents.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.incidents.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.incidents.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back billing-worker","variant":"danger"}}
          ]},
          {"id":"main.incidents.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"bell","key":"end","keys":["a"],"size":"sm","text":"Acknowledge","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let incidentsTabDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" acknowledge   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"auth v1.9.0 approved and rolling out."}]}}
      ]}
    ]}
    """##

  /// The page at step `acknowledged` (frame 11 of the recording): `main` and `dock`.
  static let acknowledgedMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"incidents","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.incidents","k":"row","p":{"align":"stretch","gap":"lg","key":"incidents"},"c":[
        {"id":"main.incidents.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.incidents.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Incident","id":"title","priority":9},{"head":"Service","id":"service","priority":7},{"head":"Severity","id":"severity","priority":8},{"head":"Status","id":"status","priority":5},{"align":"end","head":"Opened","id":"opened","mono":true,"priority":6}],"empty":"No open incidents. Every service is serving traffic.","key":"table","rows":[{"cells":{"opened":[{"s":"muted","t":"38m ago"}],"service":"billing-worker","severity":{"badge":{"text":"SEV2","tone":"warning"}},"status":[{"s":"muted","t":"Acknowledged"}],"title":{"dot":"warning","text":"p95 above 900 ms on invoice writes"}},"id":"inc-88"},{"cells":{"opened":[{"s":"muted","t":"2h ago"}],"service":"notifications","severity":{"badge":{"text":"SEV3","tone":"info"}},"status":[{"s":"muted","t":"Acknowledged"}],"title":{"dot":"info","text":"Push delivery lag in ap-south-1"}},"id":"inc-87"}],"selectable":true,"selected":"inc-88"}}
        ]},
        {"id":"main.incidents.detail","k":"card","p":{"end":"main.incidents.detail.end","head":"inc-88","key":"detail","max":{"w":"56ch"},"meta":"billing-worker","min":{"w":"44ch"}},"c":[
          {"id":"main.incidents.detail.kv","k":"kv","p":{"items":[{"k":"Incident","v":"p95 above 900 ms on invoice writes"},{"k":"Severity","v":[{"s":"warning","t":"SEV2"}]},{"k":"Status","v":"Acknowledged"},{"k":"Opened","v":"38m ago"},{"k":"Owner","v":"Payments"},{"k":"Service p95","v":[{"s":"mono","t":"940 ms"}]}],"key":"kv"}},
          {"id":"main.incidents.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.incidents.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.incidents.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back billing-worker","variant":"danger"}}
          ]},
          {"id":"main.incidents.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"check","key":"end","keys":["a"],"size":"sm","text":"Resolve","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let acknowledgedDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" resolve   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"inc-88 acknowledged."}]}}
      ]}
    ]}
    """##

  /// The page at step `deploysAgain` (frame 12 of the recording): `main` and `dock`.
  static let deploysAgainMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"deploys","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.deploys","k":"row","p":{"align":"stretch","gap":"lg","key":"deploys"},"c":[
        {"id":"main.deploys.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.deploys.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Change","id":"change","priority":9},{"head":"Service","id":"service","priority":7},{"head":"Version","id":"version","mono":true,"priority":4},{"head":"Status","id":"status","priority":8},{"align":"end","head":"Took","id":"took","mono":true,"priority":5},{"align":"end","head":"Started","id":"at","mono":true,"priority":6}],"empty":"No deploys yet.","key":"table","rows":[{"cells":{"at":[{"s":"muted","t":"2m ago"}],"change":{"dot":"pending","text":"Batch push sends per region"},"service":"notifications","status":{"badge":{"text":"Awaiting approval","tone":"pending"}},"took":[{"s":"muted","t":"—"}],"version":"v5.0.0"},"id":"d-412"},{"cells":{"at":[{"s":"muted","t":"5m ago"}],"change":{"dot":"success","text":"Rotate session signing keys"},"service":"auth","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"5m 00s"}],"version":"v1.9.0"},"id":"d-411"},{"cells":{"at":[{"s":"muted","t":"42m ago"}],"change":{"dot":"success","text":"Raise the idle timeout to 75 s"},"service":"api-gateway","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"4m 12s"}],"version":"v2.14.3"},"id":"d-410"},{"cells":{"at":[{"s":"muted","t":"3h ago"}],"change":{"dot":"success","text":"Retry invoice writes on conflict"},"service":"billing-worker","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"6m 40s"}],"version":"v3.2.1"},"id":"d-409"},{"cells":{"at":[{"s":"muted","t":"5h ago"}],"change":{"dot":"error","text":"Move ledger writes to the queue"},"service":"billing-worker","status":{"badge":{"text":"Failed","tone":"error"}},"took":[{"s":"","t":"1m 35s"}],"version":"v3.2.0"},"id":"d-408"},{"cells":{"at":[{"s":"muted","t":"24h ago"}],"change":{"dot":"success","text":"Reindex on schema change"},"service":"search-indexer","status":{"badge":{"text":"Shipped","tone":"success"}},"took":[{"s":"","t":"10m 10s"}],"version":"v0.31.7"},"id":"d-407"}],"selectable":true,"selected":"d-412"}}
        ]},
        {"id":"main.deploys.detail","k":"card","p":{"end":"main.deploys.detail.end","head":"d-412","key":"detail","max":{"w":"56ch"},"meta":"notifications v5.0.0","min":{"w":"44ch"}},"c":[
          {"id":"main.deploys.detail.kv","k":"kv","p":{"items":[{"k":"Change","v":"Batch push sends per region"},{"k":"Status","v":[{"s":"pending","t":"Awaiting approval"}]},{"k":"Version","v":[{"s":"code","t":"v5.0.0"}]},{"k":"Author","v":"ken"},{"k":"Started","v":"2m ago"},{"k":"Took","v":[{"s":"mono","t":"—"}]}],"key":"kv"}},
          {"id":"main.deploys.detail.end","k":"button","p":{"actions":{"click":"click"},"icon":"check","key":"end","keys":["a"],"size":"sm","text":"Approve v5.0.0","variant":"primary"}}
        ]}
      ]}
    ]}
    """##

  static let deploysAgainDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"enter"},{"s":"muted","t":" approve v5.0.0   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"inc-88 acknowledged."}]}}
      ]}
    ]}
    """##

  /// The page at step `servicesAgain` (frame 13 of the recording): `main` and `dock`.
  static let servicesAgainMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"success","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"just now"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  static let servicesAgainDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"inc-88 acknowledged."}]}}
      ]}
    ]}
    """##

  /// The page at step `rollbackAsked` (frame 15 of the recording): `main` and `dock`.
  static let rollbackAskedMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"success","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"just now"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  static let rollbackAskedDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.confirm","k":"card","p":{"end":"dock.confirm.end","head":"Roll auth back to the previous release?","key":"confirm","tone":"error"},"c":[
        {"id":"dock.confirm.q","k":"text","p":{"key":"q","spans":[{"s":"muted","t":"Live traffic moves at once."}]}},
        {"id":"dock.confirm.end","k":"row","p":{"gap":"sm","key":"end"},"c":[
          {"id":"dock.confirm.end.cancel","k":"button","p":{"actions":{"click":"click"},"key":"cancel","keys":["esc"],"text":"Cancel","variant":"quiet"}},
          {"id":"dock.confirm.end.go","k":"button","p":{"actions":{"click":"click"},"key":"go","keys":["enter"],"text":"Roll back","variant":"danger"}}
        ]}
      ]},
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"inc-88 acknowledged."}]}}
      ]}
    ]}
    """##

  /// The page at step `rollbackCancelled` (frame 16 of the recording): `main` and `dock`.
  static let rollbackCancelledMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"notifications","tone":"pending","value":"1"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"row","p":{"align":"stretch","gap":"lg","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"success","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"auth"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"auth","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v1.9.0"}]},{"k":"Deployed","v":"just now"},{"k":"Owner","v":"Identity"},{"k":"Throughput","v":[{"s":"mono","t":"620"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"88 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"31%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back auth","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  static let rollbackCancelledDock = ##"""
    {"id":"dock","k":"col","p":{"gap":"sm"},"c":[
      {"id":"dock.legend","k":"row","p":{"align":"center","justify":"between","key":"legend"},"c":[
        {"id":"dock.legend.keys","k":"text","p":{"key":"keys","spans":[{"s":"key","t":"↑↓"},{"s":"muted","t":" move   "},{"s":"key","t":"tab"},{"s":"muted","t":" switch view   "},{"s":"key","t":"r"},{"s":"muted","t":" refresh   "},{"s":"key","t":"q"},{"s":"muted","t":" quit"}]}},
        {"id":"dock.legend.note","k":"text","p":{"key":"note","spans":[{"s":"muted","t":"inc-88 acknowledged."}]}}
      ]}
    ]}
    """##

  /// `main(stacked: true)` as the TypeScript source builds it (the recording holds only the side by side layout).
  static let stackedMain = ##"""
    {"id":"main","k":"col","p":{"gap":"md"},"c":[
      {"id":"main.head","k":"row","p":{"align":"center","justify":"between","key":"head"},"c":[
        {"id":"main.head.title","k":"text","p":{"key":"title","spans":[{"s":"title","t":"Production services"},{"s":"muted","t":"   5 services · 3 regions · updated just now"}]}},
        {"id":"main.head.end","k":"row","p":{"align":"center","gap":"sm","key":"end"},"c":[
          {"id":"main.head.end.status","k":"badge","p":{"key":"status","text":"2 open incidents","tone":"error"}},
          {"id":"main.head.end.refresh","k":"button","p":{"actions":{"click":"click"},"busy":false,"icon":"redo","key":"refresh","keys":["r"],"text":"Refresh"}}
        ]}
      ]},
      {"id":"main.stats","k":"stats","p":{"items":[{"label":"Requests / s","sub":"all regions","value":"3,105"},{"label":"Worst p95","sub":"billing-worker","tone":"warning","value":"940 ms"},{"label":"Unhealthy","sub":"billing-worker","tone":"error","value":"1"},{"label":"Awaiting approval","sub":"auth, notifications","tone":"pending","value":"2"}],"key":"stats"}},
      {"id":"main.nav","k":"tabs","p":{"active":"services","items":[{"id":"services","label":["Services",{"s":"muted","t":" 5"}]},{"id":"deploys","label":["Deploys",{"s":"muted","t":" 6"}]},{"id":"incidents","label":["Incidents",{"s":"muted","t":" 2"}]}],"key":"nav"}},
      {"id":"main.services","k":"col","p":{"gap":"md","key":"services"},"c":[
        {"id":"main.services.list","k":"col","p":{"basis":0,"grow":1,"key":"list"},"c":[
          {"id":"main.services.list.table","k":"table","p":{"cols":[{"grow":1,"head":"Service","id":"name","priority":9},{"head":"Health","id":"health","priority":6},{"head":"Version","id":"version","mono":true,"priority":4},{"align":"end","head":"Req/s","id":"rps","mono":true,"priority":8},{"align":"end","head":"p95","id":"p95","mono":true,"priority":7},{"head":"Trend","id":"trend","priority":2},{"head":"CPU","id":"cpu","priority":3}],"empty":"No services yet.","key":"table","rows":[{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.46}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"api-gateway"},"p95":[{"s":"","t":"112 ms"}],"rps":"1,840","trend":{"spark":{"tone":"success","values":[1535,1827,2127,2104,1769,1601,2015,2159,1964,1523,1837,2131,2099,1758,1613,2023]}},"version":"v2.14.3"},"id":"api","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.31}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"auth"},"p95":[{"s":"","t":"88 ms"}],"rps":"620","trend":{"spark":{"tone":"pending","values":[491,626,714,692,570,554,684,718,640,487,630,715,690,567,558,686]}},"version":"v1.9.0"},"id":"auth","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.88}},"health":{"badge":{"text":"Degraded","tone":"warning"}},"name":{"dot":"warning","text":"billing-worker"},"p95":[{"s":"warning","t":"940 ms"}],"rps":"210","trend":{"spark":{"tone":"warning","values":[184,238,264,248,198,214,256,261,225,185,239,264,247,197,215,257]}},"version":"v3.2.1"},"id":"billing","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.22}},"health":{"badge":{"text":"Healthy","tone":"success"}},"name":{"dot":"success","text":"search-indexer"},"p95":[{"s":"","t":"240 ms"}],"rps":"95","trend":{"spark":{"tone":"success","values":[104,86,82,102,108,96,74,94,107,104,86,83,102,108,96,73]}},"version":"v0.31.7"},"id":"search","menu":["restart","rollback"]},{"cells":{"cpu":{"meter":{"thresholds":{"bad":0.9,"warn":0.7},"value":0.18}},"health":{"badge":{"text":"Awaiting approval","tone":"pending"}},"name":{"dot":"pending","text":"notifications"},"p95":[{"s":"","t":"76 ms"}],"rps":"340","trend":{"spark":{"tone":"pending","values":[281,362,396,368,291,326,387,389,333,284,363,396,367,289,328,387]}},"version":"v5.0.0"},"id":"notify","menu":["restart","rollback"]}],"selectable":true,"selected":"api"}}
        ]},
        {"id":"main.services.detail","k":"card","p":{"head":"api-gateway","key":"detail","max":{"w":"56ch"},"meta":"us-east-1","min":{"w":"44ch"}},"c":[
          {"id":"main.services.detail.kv","k":"kv","p":{"items":[{"k":"Health","v":[{"s":"success","t":"Healthy"}]},{"k":"Version","v":[{"s":"code","t":"v2.14.3"}]},{"k":"Deployed","v":"42m ago"},{"k":"Owner","v":"Platform"},{"k":"Throughput","v":[{"s":"mono","t":"1,840"},{"s":"muted","t":" req/s"}]},{"k":"p95","v":[{"s":"mono","t":"112 ms"}]},{"k":"CPU","v":[{"s":"mono","t":"46%"}]}],"key":"kv"}},
          {"id":"main.services.detail.actions","k":"row","p":{"align":"center","gap":"sm","key":"actions"},"c":[
            {"id":"main.services.detail.actions.s","k":"button","p":{"actions":{"click":"click"},"icon":"repeat","key":"s","keys":["s"],"text":"Restart"}},
            {"id":"main.services.detail.actions.danger","k":"button","p":{"actions":{"click":"click"},"icon":"undo","key":"danger","keys":["x"],"text":"Roll back api-gateway","variant":"danger"}}
          ]}
        ]}
      ]}
    ]}
    """##

  /// The services after tick1 of `tick` under `clock.ts`, as bun gives them: `(id, rps, p95, cpu, history)`.
  static let tick1: [(String, Int, Int, Double, [Int])] = [
    (
      "api", 1_868, 106, 0.46164682239759713,
      [
        1_827, 2_127, 2_104, 1_769, 1_601, 2_015, 2_159, 1_964, 1_523, 1_837, 2_131,
        2_099, 1_758, 1_613, 2_023, 1_868,
      ]
    ),
    (
      "auth", 656, 92, 0.2968662101775408,
      [626, 714, 692, 570, 554, 684, 718, 640, 487, 630, 715, 690, 567, 558, 686, 656]
    ),
    (
      "billing", 213, 961, 0.8755478171259164,
      [238, 264, 248, 198, 214, 256, 261, 225, 185, 239, 264, 247, 197, 215, 257, 213]
    ),
    (
      "search", 101, 239, 0.21932729904539883,
      [86, 82, 102, 108, 96, 74, 94, 107, 104, 86, 83, 102, 108, 96, 73, 101]
    ),
    (
      "notify", 325, 75, 0.1648514337837696,
      [362, 396, 368, 291, 326, 387, 389, 333, 284, 363, 396, 367, 289, 328, 387, 325]
    ),
  ]

  /// The services after tick2 of `tick` under `clock.ts`, as bun gives them: `(id, rps, p95, cpu, history)`.
  static let tick2: [(String, Int, Int, Double, [Int])] = [
    (
      "api", 1_791, 106, 0.43568901540245863,
      [
        2_127, 2_104, 1_769, 1_601, 2_015, 2_159, 1_964, 1_523, 1_837, 2_131, 2_099,
        1_758, 1_613, 2_023, 1_868, 1_791,
      ]
    ),
    (
      "auth", 648, 94, 0.284017910589464,
      [714, 692, 570, 554, 684, 718, 640, 487, 630, 715, 690, 567, 558, 686, 656, 648]
    ),
    (
      "billing", 205, 917, 0.8711907344730571,
      [264, 248, 198, 214, 256, 261, 225, 185, 239, 264, 247, 197, 215, 257, 213, 205]
    ),
    (
      "search", 102, 246, 0.2070194912981242,
      [82, 102, 108, 96, 74, 94, 107, 104, 86, 83, 102, 108, 96, 73, 101, 102]
    ),
    (
      "notify", 314, 76, 0.16761637547984717,
      [396, 368, 291, 326, 387, 389, 333, 284, 363, 396, 367, 289, 328, 387, 325, 314]
    ),
  ]

}
