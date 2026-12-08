# ``TernWire``

The wire both halves of the Tern Surface Protocol share.

## Overview

`TernWire` is the Tern Surface Protocol (TSP) as Swift values: the messages a program and a terminal send each other, the nodes of a surface's document, the frame operations that change it, the events a terminal reports, and the framing that carries all of them in a pty's bytes. Each value is read from its JSON and written back to the same JSON, and what a value does not read stays in it, so a field a newer terminal adds survives the trip.

The framing runs both ways. ``ProgramMessageEncoder`` encodes a program's messages under the terminal's `apc` limit and chunks a body that is over it, and ``ProgramStreamDecoder`` reads them back out of a program's output. ``TerminalStreamDecoder`` reads a terminal's replies and events out of the bytes it writes to the program. Each decoder passes every other byte through as it came.

The module does no input or output: it holds no clock and opens no file, and the bytes in and out are the caller's. It imports nothing but CryptoKit on Apple's platforms, where CryptoKit hashes a blob for its id; everywhere else a Swift implementation of SHA-256 does.

A terminal's half, such as swift-tsp, and a framework that adds Tern as a backend use `TernWire` directly. A program's author imports `TernSDK`, which re-exports it.

## Topics

### The protocol and its messages

- ``TSPProtocol``
- ``ProgramMessage``
- ``TerminalMessage``
- ``Parameter``
- ``UnknownMessage``

### The handshake

- ``Query``
- ``HelloQuery``
- ``ProgramFeature``
- ``Reply``
- ``HelloReply``
- ``TerminalFeature``
- ``CellSize``

### Surfaces and their options

- ``Open``
- ``SurfaceMode``
- ``SurfaceFont``
- ``Close``
- ``Stylesheet``

### Frames and operations

- ``Frame``
- ``FrameOperation``
- ``TextMode``
- ``RevealPosition``
- ``ScrollAmount``

### Nodes

- ``Node``
- ``Kind``

### Attachment props

- ``AttachmentProps``
- ``AttachmentAction``
- ``AttachmentState``
- ``AttachmentVariant``

### Document props

- ``DocProps``
- ``DocComment``
- ``DocJump``

### Fleet props

- ``AgentThreadProps``
- ``ComposerToProps``
- ``FleetItem``
- ``FleetKind``
- ``FleetSentProps``
- ``FleetTarget``
- ``Swipe``
- ``TapeLaneProps``
- ``TapeProps``
- ``TapeSpanProps``
- ``TapeState``
- ``TextMark``
- ``ToolAccess``
- ``TrayProps``
- ``TrayStatus``

### Picker props

- ``PickerProps``
- ``PickerFlow``
- ``PickerFocus``
- ``PickerItemProps``
- ``PickerMarkProps``
- ``PickerPreviewPlacement``
- ``PickerSearchPlacement``
- ``PickerStripItemProps``
- ``PickerStripProps``

### Scatter chart props

- ``ScatterChartProps``
- ``ChartFrontier``
- ``ChartPoint``

### Events

- ``Event``
- ``AckEvent``
- ``ResizeEvent``
- ``ThemeEvent``
- ``MotionEvent``
- ``VisibleEvent``
- ``ToggleEvent``
- ``ItemEvent``
- ``ActionEvent``
- ``ChangeEvent``
- ``EncodedPicture``
- ``CheckoutEvent``
- ``NodeEvent``
- ``EditEvent``
- ``SendEvent``
- ``ErrorEvent``
- ``GoneEvent``
- ``CommentEvent``
- ``UncommentEvent``
- ``EditingEvent``
- ``FeaturesEvent``

### Blobs

- ``Blob``
- ``BlobsQuery``
- ``BlobsReply``
- ``SHA256Hasher``

### Framing

- ``ProgramMessageEncoder``
- ``ProgramMessageChunker``
- ``ProgramStreamDecoder``
- ``TerminalStreamDecoder``

### JSON values

- ``JSONValue``
- ``JSONRepresentable``

### Errors

- ``WireError``
- ``FramingError``
- ``ChunkDropReason``
- ``ProgramEncodingError``
