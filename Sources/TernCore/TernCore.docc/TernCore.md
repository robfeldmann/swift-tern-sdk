# ``TernCore``

The reconciler, and a program's session as a value.

## Overview

`TernCore` is what a program does on top of the wire, with no input or output of its own. It has two parts.

The reconciler turns a view into a frame's operations. A view is ``SurfaceRegions``, the `main`, `dock` and `layer` regions of a surface, each the root of a tree of ``/TernWire/Node`` values. ``Reconciler`` derives an id for every node from its place in the tree and from its `key` prop, and gives the ``/TernWire/FrameOperation`` values that turn the last view it accepted into the next; a view in which two siblings derive one id is refused whole.

``ProgramSession`` is a program's side of a session with one terminal: the handshake, the surfaces the program opens and closes, the frames it sends within the credits the terminal grants, the blobs it offers, and the events routed to the surface and node they name. It is a value. It keeps no clock, and everything it does is a return value, which its owner writes to the terminal, handles or waits on; what the owner read from the terminal arrives as its next call.

A framework that draws its own view tree, as `Examples/core-example` does, uses `TernCore` with `TernWire` and owns the terminal, the clock and the keys itself. A program's author imports `TernSDK`, which builds on `TernCore` and re-exports it. `TernCore` imports nothing but `TernWire`.

## Topics

### Views and the reconciler

- ``SurfaceRegions``
- ``Reconciler``
- ``ReconciledDocument``
- ``ReconciliationError``

### Sessions

- ``ProgramSession``
- ``TerminalCapabilities``
- ``ProgramSessionError``

### What a session returns

- ``ProgramSessionResponse``
- ``ProgramSessionWrite``
- ``ProgramSessionInput``
- ``RoutedEvent``
- ``BlobsAnswer``
- ``ProgramSessionWait``

### Plain text

- ``plain(_:columns:)-(SurfaceRegions,_)``
- ``plain(_:columns:)-(Node,_)``
