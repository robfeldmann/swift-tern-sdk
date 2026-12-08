# ``TernSDK``

Describe a program's interface as data, and let Tern draw it natively in the terminal.

## Overview

`TernSDK` is the program's half of the Tern Surface Protocol (TSP). A program builds a page of elements, the protocol's kinds such as cards, tables and forms, and `TernSDK` sends it to Tern, which lays it out and draws it, and turns what the user does back into the program's own actions. Where the terminal is not Tern, the same page is written as plain text.

`import TernSDK` is all a program needs: it also re-exports `TernWire` and `TernCore`, the modules underneath.

This program shows a finished deploy as a card that stays in the scrollback:

```swift
import TernSDK

try await show(
  Card("Deploy") {
    KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
  }
  .status(.done))
```

In a terminal that is not Tern, it prints:

```text
Deploy (done)
  service  api
  region   eu-west-1
```

## Topics

### Essentials

- <doc:GettingStarted>
- ``show(_:stylesheet:fallback:)-(Element,_,_)``
- ``ask(_:submit:font:stylesheet:update:)``
- ``Answer``
- ``Session``

### Pages and elements

- ``Page``
- ``Element``
- ``AnyElement``
- ``ElementBuilder``
- ``Handlers``
- ``Rendering``
- ``plain(_:columns:)-(Page<Action>,_)``

### Sessions

- ``PageSession``
- ``PageSessionInput``
- ``PageSessionResponse``
- ``SessionConfiguration``
- ``SessionError``
- ``SessionInput``
- ``SurfaceID``
- ``SurfaceOptions``

### Layout

- ``Col``
- ``Row``
- ``Card``
- ``Section``
- ``Split``
- ``Scroll``
- ``Empty``
- ``Rule``
- ``Spacer``
- ``CardPreview``
- ``CardVariant``
- ``EmptyVariant``
- ``RuleVariant``
- ``ScrollBar``
- ``ScrollStick``
- ``ScrollVariant``
- ``SplitDir``
- ``SplitVariant``

### Text and Code

- ``Text``
- ``Md``
- ``Math``
- ``Ansi``
- ``Rows``
- ``Diff``
- ``Code``
- ``Doc``
- ``DocMarginComment``
- ``DocHeadingJump``
- ``DocCommentRequest``
- ``CodeFold``
- ``CodeMark``
- ``DiffHunk``
- ``DiffMode``
- ``TextCite``
- ``TextMeasure``
- ``TextWrap``

### Data

- ``Badge``
- ``Kbd``
- ``Icon``
- ``Avatar``
- ``Avatars``
- ``KV``
- ``Stats``
- ``JSON``
- ``Image``
- ``Media``
- ``Attachment``
- ``Carousel``
- ``Tree``
- ``Table``
- ``AttachmentState``
- ``AttachmentVariant``
- ``AvatarSize``
- ``AvatarVariant``
- ``AvatarsItem``
- ``BuiltinImage``
- ``CarouselHeight``
- ``CarouselVariant``
- ``KVItem``
- ``KVLayout``
- ``StatsItem``
- ``TableButton``
- ``TableCell``
- ``TableColumn``
- ``TableRow``
- ``TableSort``
- ``TableSortDirection``
- ``TableVariant``
- ``TreeNode``

### Lists, Menus and Navigation

- ``Tabs``
- ``Breadcrumb``
- ``Pager``
- ``Nav``
- ``List``
- ``Item``
- ``Menu``
- ``Menubar``
- ``Picker``
- ``BreadcrumbID``
- ``BreadcrumbItem``
- ``BreadcrumbVariant``
- ``ListMax``
- ``MenuAlign``
- ``MenuVariant``
- ``MenubarMenu``
- ``MenubarVariant``
- ``NavItem``
- ``NavSubitem``
- ``NavVariant``
- ``PagerVariant``
- ``PickerAction``
- ``PickerChip``
- ``PickerColumn``
- ``PickerConfirm``
- ``PickerFact``
- ``PickerFocus``
- ``PickerFormat``
- ``PickerHit``
- ``PickerItem``
- ``PickerLayout``
- ``PickerMark``
- ``PickerNode``
- ``PickerOrder``
- ``PickerPreview``
- ``PickerScope``
- ``PickerSize``
- ``PickerState``
- ``PickerStrip``
- ``PickerStripItem``
- ``PickerTab``
- ``TabsItem``
- ``TabsVariant``

### Progress and Motion

- ``Spinner``
- ``Shimmer``
- ``Skeleton``
- ``Elapsed``
- ``Rate``
- ``Effort``
- ``ProgressView``
- ``Meter``
- ``Chart``
- ``ChartBar``
- ``ChartCol``
- ``ChartMark``
- ``ChartSegment``
- ``ChartSeries``
- ``ChartValue``
- ``EffortLevel``
- ``ElapsedFormat``
- ``MeterMark``
- ``MeterSize``
- ``MeterStyle``
- ``ShimmerMode``
- ``ShimmerPalette``
- ``SkeletonShape``
- ``SkeletonVariant``
- ``SpinnerStyle``

### Inputs and Buttons

- ``Button``
- ``Buttons``
- ``Switch``
- ``Slider``
- ``Select``
- ``Otp``
- ``Field``
- ``Editor``
- ``Input``
- ``CalendarView``
- ``DateView``
- ``ButtonsVariant``
- ``CalendarMark``
- ``CalendarPreset``
- ``CalendarValue``
- ``CalendarVariant``
- ``CalendarWeekStart``
- ``EditorButton``
- ``EditorDecor``
- ``EditorVariant``
- ``FieldVariant``
- ``OtpMask``
- ``OtpState``
- ``OtpVariant``
- ``SelectOption``
- ``SelectVariant``
- ``SliderFormat``
- ``SliderTicks``
- ``SliderVariant``
- ``SwitchVariant``

### Bars, Toasts and Overlays

- ``Status``
- ``Seg``
- ``Toast``
- ``Overlay``
- ``OverlayAnchor``
- ``OverlayAnchorSide``
- ``OverlaySide``
- ``OverlaySize``
- ``OverlayVariant``
- ``SegSide``

### Agent, Chat and Task Kinds

- ``Checklist``
- ``Suggestions``
- ``Block``
- ``Agent``
- ``Tool``
- ``Message``
- ``Stacktrace``
- ``Trace``
- ``Questions``
- ``Prefs``
- ``AgentRetry``
- ``AgentStats``
- ``AgentStatus``
- ``AgentTool``
- ``BlockState``
- ``ChecklistItem``
- ``ChecklistItemStatus``
- ``ChecklistMode``
- ``ChecklistPhase``
- ``MessageReaction``
- ``MessageReveal``
- ``MessageSide``
- ``MessageVariant``
- ``PrefsChoiceStyle``
- ``PrefsControl``
- ``PrefsEditing``
- ``PrefsOption``
- ``PrefsPage``
- ``PrefsRow``
- ``PrefsSection``
- ``PrefsSelection``
- ``PrefsValue``
- ``Question``
- ``QuestionAnswer``
- ``QuestionChoice``
- ``QuestionOther``
- ``QuestionsVariant``
- ``StackCode``
- ``StackError``
- ``StackFrame``
- ``StacktraceVariant``
- ``SuggestionsItem``
- ``SuggestionsVariant``
- ``ToolApproval``
- ``ToolAsk``
- ``ToolButton``
- ``ToolConfirm``
- ``ToolFrame``
- ``ToolPreview``
- ``ToolScope``
- ``ToolTargetKind``
- ``TraceLine``
- ``TraceSource``
- ``TraceVariant``

### HTML Elements

- ``El``
- ``ElInput``
- ``ElContent``
- ``ElBuilder``
- ``ElAttr``
- ``ElType``
- ``FormValues``

### Spans

- ``Citation``
- ``SpanEffect``
- ``SpanToken``
- ``Spans``
- ``SpansConvertible``
- ``TextSpan``

### Values that many kinds take

- ``Act``
- ``Alignment``
- ``AppIcon``
- ``Basis``
- ``ButtonVariant``
- ``Chip``
- ``ControlSize``
- ``Extent``
- ``IconAct``
- ``IconName``
- ``Justification``
- ``Mark``
- ``MenuItem``
- ``MeterPart``
- ``NamedValue``
- ``Spacing``
- ``Thresholds``
- ``Tone``
- ``Truncation``
- ``WorkStatus``

### Terminal

- ``ClipboardPacket``
- ``Key``
- ``Terminal``
- ``TerminalError``
- ``TerminalInput``
- ``TerminalModes``
- ``TerminalRead``
- ``TerminalSize``
- ``TerminalWaker``
- ``Tty``
