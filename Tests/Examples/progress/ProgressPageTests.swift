import CustomDump
import Foundation
import TernSDK
import Testing

@testable import progress

/// The build's page at the steps the TypeScript example's recording shows, its helpers
/// and the plain path's bar.
struct ProgressPageTests {
  /// The page the build opens with, against the TypeScript recording's first frame: `done` 0, no log.
  @Test
  func
    `the opening page is the running card with an empty log, a Resolving spinner and a 0/6 bar`()
  {
    expectNoDifference(
      buildPage(done: 0, took: nil, log: "").render().regions.main,
      Node(
        id: "main", kind: "col",
        children: [
          Node(
            id: "main.build", kind: "card",
            props: [
              "head": .string("Building tern-sdk"),
              "key": .string("build"),
              "status": .string("running"),
              "tone": .string("accent"),
            ],
            children: [
              Node(
                id: "main.build.now", kind: "row",
                props: [
                  "gap": .string("md"),
                  "key": .string("now"),
                ],
                children: [
                  Node(
                    id: "main.build.now.spin", kind: "spinner",
                    props: [
                      "key": .string("spin"),
                      "label": .string("Resolving"),
                      "style": .string("dots"),
                    ]
                  ),
                  Node(
                    id: "main.build.now.time", kind: "elapsed",
                    props: [
                      "age": .integer(0),
                      "key": .string("time"),
                    ]
                  ),
                ]
              ),
              Node(
                id: "main.build.log", kind: "ansi",
                props: [
                  "key": .string("log"),
                  "text": .string(""),
                ]
              ),
              Node(
                id: "main.build.bar", kind: "progress",
                props: [
                  "key": .string("bar"),
                  "label": .string("0/6"),
                  "value": .number(0.0),
                ]
              ),
            ]
          )
        ]
      ))
  }

  /// The page after the first step's line is logged, against the recording's second frame.
  @Test
  func `the page after step 0 starts holds its first log line and the Resolving spinner`()
  {
    expectNoDifference(
      buildPage(done: 0, took: nil, log: "\u{1B}[2m12:00:00\u{1B}[0m Resolving...")
        .render().regions.main,
      Node(
        id: "main", kind: "col",
        children: [
          Node(
            id: "main.build", kind: "card",
            props: [
              "head": .string("Building tern-sdk"),
              "key": .string("build"),
              "status": .string("running"),
              "tone": .string("accent"),
            ],
            children: [
              Node(
                id: "main.build.now", kind: "row",
                props: [
                  "gap": .string("md"),
                  "key": .string("now"),
                ],
                children: [
                  Node(
                    id: "main.build.now.spin", kind: "spinner",
                    props: [
                      "key": .string("spin"),
                      "label": .string("Resolving"),
                      "style": .string("dots"),
                    ]
                  ),
                  Node(
                    id: "main.build.now.time", kind: "elapsed",
                    props: [
                      "age": .integer(0),
                      "key": .string("time"),
                    ]
                  ),
                ]
              ),
              Node(
                id: "main.build.log", kind: "ansi",
                props: [
                  "key": .string("log"),
                  "text": .string("\u{1B}[2m12:00:00\u{1B}[0m Resolving..."),
                ]
              ),
              Node(
                id: "main.build.bar", kind: "progress",
                props: [
                  "key": .string("bar"),
                  "label": .string("0/6"),
                  "value": .number(0.0),
                ]
              ),
            ]
          )
        ]
      ))
  }

  /// The page once three steps are done, against the recording's seventh frame.
  @Test
  func
    `the page after step 3 holds three finished lines, the Linking spinner and a half bar`()
  {
    expectNoDifference(
      buildPage(
        done: 3, took: nil,
        log: "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:00\u{1B}[0m Compiling... \u{1B}[32mok\u{1B}[0m\r\n"
      ).render().regions.main,
      Node(
        id: "main", kind: "col",
        children: [
          Node(
            id: "main.build", kind: "card",
            props: [
              "head": .string("Building tern-sdk"),
              "key": .string("build"),
              "status": .string("running"),
              "tone": .string("accent"),
            ],
            children: [
              Node(
                id: "main.build.now", kind: "row",
                props: [
                  "gap": .string("md"),
                  "key": .string("now"),
                ],
                children: [
                  Node(
                    id: "main.build.now.spin", kind: "spinner",
                    props: [
                      "key": .string("spin"),
                      "label": .string("Linking"),
                      "style": .string("dots"),
                    ]
                  ),
                  Node(
                    id: "main.build.now.time", kind: "elapsed",
                    props: [
                      "age": .integer(0),
                      "key": .string("time"),
                    ]
                  ),
                ]
              ),
              Node(
                id: "main.build.log", kind: "ansi",
                props: [
                  "key": .string("log"),
                  "text": .string(
                    "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:00\u{1B}[0m Compiling... \u{1B}[32mok\u{1B}[0m\r\n"
                  ),
                ]
              ),
              Node(
                id: "main.build.bar", kind: "progress",
                props: [
                  "key": .string("bar"),
                  "label": .string("3/6"),
                  "value": .number(0.5),
                ]
              ),
            ]
          )
        ]
      ))
  }

  /// The page once the build is done in 2.7 s, against the recording's last frame.
  @Test
  func `the finished page is a done, success card with Finished and the time it took`() {
    expectNoDifference(
      buildPage(
        done: 6, took: 2_700,
        log: "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:00\u{1B}[0m Compiling... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:01\u{1B}[0m Linking... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:01\u{1B}[0m Testing... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:02\u{1B}[0m Packaging... \u{1B}[32mok\u{1B}[0m\r\n"
      ).render().regions.main,
      Node(
        id: "main", kind: "col",
        children: [
          Node(
            id: "main.build", kind: "card",
            props: [
              "head": .string("Building tern-sdk"),
              "key": .string("build"),
              "status": .string("done"),
              "tone": .string("success"),
            ],
            children: [
              Node(
                id: "main.build.now", kind: "row",
                props: [
                  "gap": .string("md"),
                  "key": .string("now"),
                ],
                children: [
                  Node(
                    id: "main.build.now.spin", kind: "text",
                    props: [
                      "key": .string("spin"),
                      "text": .string("Finished"),
                    ]
                  ),
                  Node(
                    id: "main.build.now.time", kind: "elapsed",
                    props: [
                      "key": .string("time"),
                      "stopped": .integer(2_700),
                    ]
                  ),
                ]
              ),
              Node(
                id: "main.build.log", kind: "ansi",
                props: [
                  "key": .string("log"),
                  "text": .string(
                    "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:00\u{1B}[0m Compiling... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:01\u{1B}[0m Linking... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:01\u{1B}[0m Testing... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:02\u{1B}[0m Packaging... \u{1B}[32mok\u{1B}[0m\r\n"
                  ),
                ]
              ),
              Node(
                id: "main.build.bar", kind: "progress",
                props: [
                  "key": .string("bar"),
                  "label": .string("6/6"),
                  "value": .number(1.0),
                ]
              ),
            ]
          )
        ]
      ))
  }

  /// The page after Control-C stopped the build after two steps, 900 ms in. The TypeScript source
  /// renders `view(steps.length, took)` whatever the step, so the bar reads 6/6; the recording
  /// holds no stop, so this is the recording's last frame with the log and the time it had.
  @Test
  func `the page after a stop shows the finished card with the log as far as it got`() {
    expectNoDifference(
      buildPage(
        done: 6, took: 900,
        log: "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
          + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
      ).render().regions.main,
      Node(
        id: "main", kind: "col",
        children: [
          Node(
            id: "main.build", kind: "card",
            props: [
              "head": .string("Building tern-sdk"),
              "key": .string("build"),
              "status": .string("done"),
              "tone": .string("success"),
            ],
            children: [
              Node(
                id: "main.build.now", kind: "row",
                props: [
                  "gap": .string("md"),
                  "key": .string("now"),
                ],
                children: [
                  Node(
                    id: "main.build.now.spin", kind: "text",
                    props: [
                      "key": .string("spin"),
                      "text": .string("Finished"),
                    ]
                  ),
                  Node(
                    id: "main.build.now.time", kind: "elapsed",
                    props: [
                      "key": .string("time"),
                      "stopped": .integer(900),
                    ]
                  ),
                ]
              ),
              Node(
                id: "main.build.log", kind: "ansi",
                props: [
                  "key": .string("log"),
                  "text": .string(
                    "\u{1B}[2m12:00:00\u{1B}[0m Resolving... \u{1B}[32mok\u{1B}[0m\r\n"
                      + "\u{1B}[2m12:00:00\u{1B}[0m Fetching... \u{1B}[32mok\u{1B}[0m\r\n"
                  ),
                ]
              ),
              Node(
                id: "main.build.bar", kind: "progress",
                props: [
                  "key": .string("bar"),
                  "label": .string("6/6"),
                  "value": .number(1.0),
                ]
              ),
            ]
          )
        ]
      ))
  }

  // MARK: Pieces

  /// The bar at the fractions TypeScript's `bar` was run on: none, 0, 0.5, 1, 1/3, 0.17,
  /// 0.025 (a tie that rounds up) and, clamped, -0.5 and 2.
  @Test func `the bar fills a clamped fraction of 20 cells and says its percent`() {
    expectNoDifference(
      [
        bar(nil), bar(0), bar(0.5), bar(1), bar(1.0 / 3), bar(0.17), bar(0.025),
        bar(-0.5),
        bar(2),
      ],
      [
        "[--------------------]",
        "[--------------------] 0%",
        "[##########----------] 50%",
        "[####################] 100%",
        "[#######-------------] 33%",
        "[###-----------------] 17%",
        "[#-------------------] 3%",
        "[--------------------] 0%",
        "[####################] 100%",
      ])
  }

  /// `bar(0.5, 8)` and `bar(undefined, 4)` in TypeScript.
  @Test func `the bar takes a width`() {
    expectNoDifference(
      [bar(0.5, width: 8), bar(nil, width: 4)], ["[####----] 50%", "[----]"])
  }

  /// `new Date().toISOString().slice(11, 19)`: the UTC time of day, to the second below.
  @Test
  func `a log line is stamped with the UTC time of day, rounded down to the second`() {
    let noon = Date(timeIntervalSince1970: 1_788_004_800)
    expectNoDifference(
      [
        logLine("Resolving", at: noon),
        logLine("Linking", at: noon.addingTimeInterval(1.35)),
        logLine("Packaging", at: noon.addingTimeInterval(11 * 3_600 + 59 * 60 + 59.9)),
        logLine("Next", at: noon.addingTimeInterval(12 * 3_600)),
      ],
      [
        "\u{1B}[2m12:00:00\u{1B}[0m Resolving...",
        "\u{1B}[2m12:00:01\u{1B}[0m Linking...",
        "\u{1B}[2m23:59:59\u{1B}[0m Packaging...",
        "\u{1B}[2m00:00:00\u{1B}[0m Next...",
      ])
  }

  /// `((t / 1000).toFixed(1))` for the times run in bun: 3150 ms and 1050 ms are not ties
  /// in binary, 2250 ms and 1250 ms are.
  @Test func `the done line gives seconds to a tenth as JavaScript's toFixed does`() {
    expectNoDifference(
      [0, 450, 2_700, 2_250, 3_150, 1_250, 2_749, 1_050, 999, 60_000, 12_345].map {
        doneLine(took: $0)
      },
      [
        "Done in 0.0s", "Done in 0.5s", "Done in 2.7s", "Done in 2.3s", "Done in 3.1s",
        "Done in 1.3s", "Done in 2.7s", "Done in 1.1s", "Done in 1.0s", "Done in 60.0s",
        "Done in 12.3s",
      ])
  }

  /// The six steps, in the order the recording's spinner labels name them.
  @Test func `the steps are the six the TypeScript example names, 450 ms each`() {
    expectNoDifference(
      steps, ["Resolving", "Fetching", "Compiling", "Linking", "Testing", "Packaging"])
    #expect(stepDuration == .milliseconds(450))
  }
}
