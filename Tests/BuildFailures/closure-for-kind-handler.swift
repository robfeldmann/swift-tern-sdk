import TernSDK

enum AppAction {
  case open
  case refresh
}

/// A closure where a kind's own handler takes an action, in a page two levels deep:
/// reported on the closure's line, with what to write.

func itemSelect() -> some Element<AppAction> {
  Col {
    Row {
      Item("Deploy").onSelect {}  // error: 'onSelect' is unavailable
    }
  }
}

func itemActivate() -> some Element<AppAction> {
  Col {
    Row {
      Item("Deploy").onActivate {}  // error: 'onActivate' is unavailable
    }
  }
}

func attachmentRemove() -> some Element<AppAction> {
  Col {
    Row {
      Attachment("log.txt").onRemove {}  // error: 'onRemove' is unavailable
    }
  }
}

func attachmentRetry() -> some Element<AppAction> {
  Col {
    Row {
      Attachment("log.txt").onRetry {}  // error: 'onRetry' is unavailable
    }
  }
}

func editorFocus() -> some Element<AppAction> {
  Col {
    Row {
      Editor().onFocus {}  // error: 'onFocus' is unavailable
    }
  }
}

func editorUndo() -> some Element<AppAction> {
  Col {
    Row {
      Editor().onUndo {}  // error: 'onUndo' is unavailable
    }
  }
}

func inputClear() -> some Element<AppAction> {
  Col {
    Row {
      Input().onClear {}  // error: 'onClear' is unavailable
    }
  }
}

func inputIncrement() -> some Element<AppAction> {
  Col {
    Row {
      Input().onIncrement {}  // error: 'onIncrement' is unavailable
    }
  }
}

func inputDecrement() -> some Element<AppAction> {
  Col {
    Row {
      Input().onDecrement {}  // error: 'onDecrement' is unavailable
    }
  }
}

func inputFocus() -> some Element<AppAction> {
  Col {
    Row {
      Input().onFocus {}  // error: 'onFocus' is unavailable
    }
  }
}

func inputUndo() -> some Element<AppAction> {
  Col {
    Row {
      Input().onUndo {}  // error: 'onUndo' is unavailable
    }
  }
}

func checklistActivate() -> some Element<AppAction> {
  Col {
    Row {
      Checklist().onActivate {}  // error: 'onActivate' is unavailable
    }
  }
}
