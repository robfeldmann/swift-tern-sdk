import CustomDump
import Foundation
import TernSDK
import Testing

@testable import progress

/// The build's page at the steps the TypeScript example's recording shows, its helpers
/// and the plain path's bar.
struct ProgressPageTests {
  /// `(took / 1000).toFixed(1)` as bun printed it for every `took` from 0 to 5,000 ms in
  /// steps of 50, so every tie and every boundary beside one: a table made once with
  /// `for (let t = 0; t <= 5000; t += 50) out.push((t / 1000).toFixed(1))`.
  static let toFixed = """
    0.0 0.1 0.1 0.1 0.2 0.3 0.3 0.3 0.4 0.5 0.5 0.6 0.6 0.7 0.7 0.8 0.8 0.8 0.9 0.9 1.0 1.1
    1.1 1.1 1.2 1.3 1.3 1.4 1.4 1.4 1.5 1.6 1.6 1.6 1.7 1.8 1.8 1.9 1.9 1.9 2.0 2.0 2.1 2.1
    2.2 2.3 2.3 2.4 2.4 2.5 2.5 2.5 2.6 2.6 2.7 2.8 2.8 2.9 2.9 3.0 3.0 3.0 3.1 3.1 3.2 3.3
    3.3 3.4 3.4 3.5 3.5 3.5 3.6 3.6 3.7 3.8 3.8 3.9 3.9 4.0 4.0 4.0 4.1 4.2 4.2 4.3 4.3 4.3
    4.4 4.5 4.5 4.5 4.6 4.7 4.7 4.8 4.8 4.8 4.9 5.0 5.0
    """.split(whereSeparator: \.isWhitespace).map(String.init)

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
        logLine("Tens", at: noon.addingTimeInterval(-7_200 + 10 * 60 + 10)),
      ],
      [
        "\u{1B}[2m12:00:00\u{1B}[0m Resolving...",
        "\u{1B}[2m12:00:01\u{1B}[0m Linking...",
        "\u{1B}[2m23:59:59\u{1B}[0m Packaging...",
        "\u{1B}[2m00:00:00\u{1B}[0m Next...",
        "\u{1B}[2m10:10:10\u{1B}[0m Tens...",
      ])
  }

  @Test func `the done line gives seconds to a tenth as JavaScript's toFixed does`() {
    expectNoDifference(
      stride(from: 0, through: 5_000, by: 50).map { doneLine(took: $0) },
      Self.toFixed.map { "Done in \($0)s" })
    expectNoDifference(doneLine(took: 2_700), "Done in 2.7s")
    expectNoDifference(
      [2_749, 999, 60_000, 12_345].map { doneLine(took: $0) },
      ["Done in 2.7s", "Done in 1.0s", "Done in 60.0s", "Done in 12.3s"])
    // A clock that stepped back: bun's `(took / 1000).toFixed(1)` for these, the sign first.
    expectNoDifference(
      [-1, -40, -50, -100, -150, -250, -350, -450, -2_650, -2_750, -5_000].map {
        doneLine(took: $0)
      },
      [
        "-0.0", "-0.0", "-0.1", "-0.1", "-0.1", "-0.3", "-0.3", "-0.5", "-2.6", "-2.8",
        "-5.0",
      ]
      .map { "Done in \($0)s" })
  }

  /// The six steps, in the order the recording's spinner labels name them.
  @Test func `the steps are the six the TypeScript example names, 450 ms each`() {
    expectNoDifference(
      steps, ["Resolving", "Fetching", "Compiling", "Linking", "Testing", "Packaging"])
    #expect(stepDuration == .milliseconds(450))
  }
}
