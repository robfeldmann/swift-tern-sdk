import TernWire

extension ProgramSession {
  /// Reads `bytes` the terminal wrote: the protocol's replies and events are taken out
  /// and acted on, and every other byte is handed back unchanged, in order with them.
  /// A read that leaves the start of an escape sequence undecided names the wait
  /// ``ProgramSessionWait/Reason/undecidedInput`` again. While the session waits for the
  /// `hello` reply, the bytes, failures and DA1 answers it reads are held until the
  /// reply decides and then follow `.handshake(…)`, with ``Probe/withDeviceAttributes``;
  /// with ``Probe/alone`` they come out at once, in the response of the read that
  /// brought them, and only events wait for the reply.
  public mutating func read(_ bytes: Span<UInt8>) -> ProgramSessionResponse {
    writes.beginResponse()
    var response = ProgramSessionResponse()
    guard handshake.phase != .unstarted else {
      if !bytes.isEmpty {
        var copy: [UInt8] = []
        copy.reserveCapacity(bytes.count)
        for index in bytes.indices {
          copy.append(bytes[index])
        }
        response.inputs.append(.bytes(copy))
      }
      return response
    }
    for item in decoder.feed(bytes) {
      process(item, into: &response)
    }
    if decoder.hasUndecidedBytes {
      response.waits.append(
        ProgramSessionWait(reason: .undecidedInput, duration: Self.undecidedInputDelay))
    }
    return response
  }

  /// Reads `bytes` the terminal wrote; see ``read(_:)-(Span<UInt8>)``.
  public mutating func read(_ bytes: [UInt8]) -> ProgramSessionResponse {
    read(bytes.span)
  }

  /// The DA1 its owner sent after a `hello` query sent ``Probe/alone`` was answered:
  /// before the reply, the terminal is not Tern. Nothing after the reply, or with
  /// ``Probe/withDeviceAttributes``.
  public mutating func deviceAttributesAnswered() -> ProgramSessionResponse {
    writes.beginResponse()
    var response = ProgramSessionResponse()
    if handshake.isAwaitingReply, handshake.configuration.probe == .alone {
      fail(.deviceAttributesFirst, into: &response)
    }
    return response
  }

  /// The wait for `reason` ran out. Nothing when the session no longer waits for it.
  public mutating func timeOut(
    _ reason: ProgramSessionWait.Reason
  ) -> ProgramSessionResponse {
    writes.beginResponse()
    var response = ProgramSessionResponse()
    switch reason {
    case .helloReply:
      if handshake.isAwaitingReply {
        fail(.unanswered, into: &response)
      }
    case .undecidedInput:
      if decoder.hasUndecidedBytes {
        process(.bytes(decoder.flush()), into: &response)
      }
    case .blobsReply:
      switch handshake.phase {
      case .assumed, .answered:
        if let input = blobs.timeOut() {
          response.inputs.append(input)
        }
      case .unstarted, .waiting, .notTern:
        break
      }
    }
    return response
  }

  /// Ends the handshake without Tern, and hands out what was held, in order.
  mutating func fail(
    _ reason: NotTernReason, into response: inout ProgramSessionResponse
  ) {
    let wasAssumed = handshake.phase == .assumed
    handshake.fail(reason)
    if wasAssumed {
      // The reference: close the surfaces and paint with the program's own renderer.
      // A refusal of one of these writes changes nothing back.
      for index in surfaces.entries.indices where surfaces.entries[index].isOpen {
        let (message, undo) = surfaces.abandon(at: index)
        // An `x` holds no blob, so encoding it cannot fail.
        if let write = try? writes.write(message, undo: undo, encoder: &encoder) {
          response.writes.append(write)
        }
      }
    }
    response.inputs.append(.handshake(.notTern(reason)))
    if let input = blobs.timeOut() {
      response.inputs.append(input)
    }
    for item in handshake.takeHeld() {
      process(item, into: &response)
    }
  }

  /// Ends the handshake with the terminal's reply, and hands out what was held, in
  /// order.
  private mutating func answer(
    _ reply: HelloReply, into response: inout ProgramSessionResponse
  ) {
    let answered = TerminalCapabilities(reply)
    let wasAssumed = handshake.phase == .assumed
    handshake.answer(answered)
    encoder.limit = answered.bodyLimit
    if wasAssumed {
      response.inputs.append(.capabilities(answered))
      response.inputs.append(.handshake(.answered))
    } else {
      response.inputs.append(.handshake(.answered))
      response.inputs.append(.capabilities(answered))
    }
    for item in handshake.takeHeld() {
      process(item, into: &response)
    }
  }

  /// Acts on one item of the terminal's output as the phase says.
  mutating func process(
    _ item: TerminalStreamDecoder.Item, into response: inout ProgramSessionResponse
  ) {
    switch item {
    case .bytes(let bytes):
      if handshake.holdsInput {
        handshake.held.append(item)
      } else {
        response.inputs.append(.bytes(bytes))
      }
    case .failure(let failure):
      if handshake.holdsInput {
        handshake.held.append(item)
      } else {
        response.inputs.append(.failure(failure))
      }
    case .deviceAttributes(let bytes):
      processDeviceAttributes(bytes, into: &response)
    case .message(.reply(.hello(let reply))):
      if handshake.isAwaitingReply {
        answer(reply, into: &response)
      }
    case .message(.reply(.blobs(let reply))):
      processBlobsReply(reply, into: &response)
    case .message(.reply(.other(let fields))):
      if fields["r"] == .string("blobs") {
        processBlobsReply(nil, into: &response)
      }
    case .message(.event(let event)):
      processEvent(event, into: &response)
    case .message(.other):
      break
    }
  }

  /// A `blobs` reply, or nil for one that is malformed: the reply of a query once the
  /// session runs.
  private mutating func processBlobsReply(
    _ reply: BlobsReply?, into response: inout ProgramSessionResponse
  ) {
    switch handshake.phase {
    case .assumed, .answered:
      if let input = blobs.receive(reply) {
        response.inputs.append(input)
      }
    case .unstarted, .waiting, .notTern:
      break
    }
  }

  /// A DA1 answer: the handshake's own while the reply is awaited and the session sent
  /// DA1 itself, or the first after the reply, and otherwise the program's input.
  private mutating func processDeviceAttributes(
    _ bytes: [UInt8], into response: inout ProgramSessionResponse
  ) {
    let withQuery = handshake.configuration.probe == .withDeviceAttributes
    switch handshake.phase {
    case .waiting, .assumed:
      if withQuery {
        fail(.deviceAttributesFirst, into: &response)
      } else {
        response.inputs.append(.deviceAttributes(bytes))
      }
    case .answered:
      if withQuery, !handshake.ownDeviceAttributesTaken {
        handshake.ownDeviceAttributesTaken = true
      } else {
        response.inputs.append(.deviceAttributes(bytes))
      }
    case .unstarted, .notTern:
      response.inputs.append(.deviceAttributes(bytes))
    }
  }

  /// An event: held, routed to its surface and node, or, with no Tern, handed out.
  private mutating func processEvent(
    _ event: Event, into response: inout ProgramSessionResponse
  ) {
    switch handshake.phase {
    case .waiting:
      handshake.held.append(.message(.event(event)))
    case .assumed, .answered:
      if var current = handshake.capabilities, current.apply(event) {
        handshake.capabilities = current
        response.inputs.append(.capabilities(current))
      }
      let credits = handshake.capabilities?.credits ?? TSPProtocol.defaultCredits
      let received = surfaces.receive(event, credits: credits)
      for (message, undo) in received.messages {
        // A frame holds no blob, so encoding it cannot fail.
        if let write = try? writes.write(message, undo: undo, encoder: &encoder) {
          response.writes.append(write)
        }
      }
      response.inputs.append(contentsOf: received.inputs)
    case .unstarted, .notTern:
      response.inputs.append(.event(RoutedEvent(surface: nil, node: nil, event: event)))
    }
  }
}
