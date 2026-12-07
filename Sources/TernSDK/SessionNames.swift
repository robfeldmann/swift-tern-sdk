public import TernCore

/// How a ``Session`` names one of its surfaces: the protocol's id for it, and which
/// opening of that id it is, so a surface closed and opened again under the same id is a
/// new one and the old name is refused. ``Session/openSurface(_:)`` gives one, and every
/// call on a surface takes it.
public typealias SurfaceID = ProgramSession.SurfaceID

/// What a surface is opened with: its id, mode, title, role and font, and whether it
/// listens, adopts a surface the terminal still holds, is kept at its close, can be
/// closed without asking or is a chat. ``Session/openSurface(_:)`` takes it.
public typealias SurfaceOptions = ProgramSession.SurfaceOptions

/// How a session starts: the `hello` query it opens with, whether a DA1 request goes with
/// it and whether the session waits for the reply. ``Session/connect(_:)`` takes it, and
/// ``Session/connect(app:)`` builds one from a program's name.
public typealias SessionConfiguration = ProgramSession.Configuration
