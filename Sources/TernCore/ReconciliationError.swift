/// Why the reconciler refused a view: the view is refused whole, nothing is sent for it,
/// and the last view it accepted stays the one the next is reconciled against.
public enum ReconciliationError: Error, Equatable {
  /// Two children of the node `parent` (its id) derive one id, `parent.key`: two keys
  /// that are one string, or a key that is another child's index or number in decimal.
  /// Of the duplicates in a view, the one named is the first met in the order the nodes
  /// are written, a parent before its children.
  case duplicateID(parent: String, key: String)
}
