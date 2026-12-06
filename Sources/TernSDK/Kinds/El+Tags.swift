import TernWire

/// A `div` element (`el`, tag `div`): a block, with no role of its own. Its content's
/// leading strings are its `text`.
public func div<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("div", content())
}

/// A `span` element (`el`, tag `span`): inline, with no role of its own. Its content's
/// leading strings are its `text`.
public func span<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("span", content())
}

/// A `p` element (`el`, tag `p`): a paragraph, a block with a margin of `1em 0`. Its
/// content's leading strings are its `text`.
public func p<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("p", content())
}

/// A `section` element (`el`, tag `section`): a block, a region when it is named
/// (`aria`). Its content's leading strings are its `text`.
public func section<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("section", content())
}

/// A `header` element (`el`, tag `header`): a block, a banner, or a section's header
/// inside an `article`, `aside`, `main`, `nav` or `section`. Its content's leading
/// strings are its `text`.
public func header<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("header", content())
}

/// A `footer` element (`el`, tag `footer`): a block, content info, or a section's footer
/// inside an `article`, `aside`, `main`, `nav` or `section`. Its content's leading
/// strings are its `text`.
public func footer<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("footer", content())
}

/// A `nav` element (`el`, tag `nav`): a block of navigation. Its content's leading
/// strings are its `text`.
public func nav<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("nav", content())
}

/// A `aside` element (`el`, tag `aside`): a block of complementary content. Its content's
/// leading strings are its `text`.
public func aside<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("aside", content())
}

/// A `main` element (`el`, tag `main`): a block, the main content. Its content's leading
/// strings are its `text`.
public func main<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("main", content())
}

/// A `article` element (`el`, tag `article`): a block, an article. Its content's leading
/// strings are its `text`.
public func article<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("article", content())
}

/// A `figure` element (`el`, tag `figure`): a block, a figure, with a margin of `1em
/// 40px`. Its content's leading strings are its `text`.
public func figure<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("figure", content())
}

/// A `blockquote` element (`el`, tag `blockquote`): a block quote, with a margin of `1em
/// 40px`. Its content's leading strings are its `text`.
public func blockquote<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("blockquote", content())
}

/// A `ul` element (`el`, tag `ul`): a list with bullets, its items `li`. Its content's
/// leading strings are its `text`.
public func ul<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("ul", content())
}

/// A `ol` element (`el`, tag `ol`): a numbered list, its items `li`. Its content's
/// leading strings are its `text`.
public func ol<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("ol", content())
}

/// A `li` element (`el`, tag `li`): an item of a `ul` or `ol`. Its content's leading
/// strings are its `text`.
public func li<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("li", content())
}

/// A `dl` element (`el`, tag `dl`): a description list of `dt` terms and `dd`
/// definitions. Its content's leading strings are its `text`.
public func dl<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("dl", content())
}

/// A `dt` element (`el`, tag `dt`): a term of a `dl`. Its content's leading strings are
/// its `text`.
public func dt<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("dt", content())
}

/// A `dd` element (`el`, tag `dd`): a definition of a `dl`, indented. Its content's
/// leading strings are its `text`.
public func dd<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("dd", content())
}

/// A `h1` element (`el`, tag `h1`): a heading of the first level, at `2em` and bold. Its
/// content's leading strings are its `text`.
public func h1<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("h1", content())
}

/// A `h2` element (`el`, tag `h2`): a heading of the second level, at `1.5em` and bold.
/// Its content's leading strings are its `text`.
public func h2<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("h2", content())
}

/// A `h3` element (`el`, tag `h3`): a heading of the third level, at `1.17em` and bold.
/// Its content's leading strings are its `text`.
public func h3<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("h3", content())
}

/// A `h4` element (`el`, tag `h4`): a heading of the fourth level, bold. Its content's
/// leading strings are its `text`.
public func h4<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("h4", content())
}

/// A `pre` element (`el`, tag `pre`): a block that keeps its spaces and line breaks. Its
/// content's leading strings are its `text`.
public func pre<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("pre", content())
}

/// A `code` element (`el`, tag `code`): inline code, in the monospace face. Its content's
/// leading strings are its `text`.
public func code<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("code", content())
}

/// A `kbd` element (`el`, tag `kbd`): inline keys, in the monospace face. Its content's
/// leading strings are its `text`.
public func kbd<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("kbd", content())
}

/// A `strong` element (`el`, tag `strong`): inline and bold, strong importance. Its
/// content's leading strings are its `text`.
public func strong<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("strong", content())
}

/// A `b` element (`el`, tag `b`): inline and bold. Its content's leading strings are its
/// `text`.
public func b<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("b", content())
}

/// A `em` element (`el`, tag `em`): inline and italic, emphasis. Its content's leading
/// strings are its `text`.
public func em<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("em", content())
}

/// A `i` element (`el`, tag `i`): inline and italic. Its content's leading strings are
/// its `text`.
public func i<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("i", content())
}

/// A `del` element (`el`, tag `del`): inline and struck through, deleted content. Its
/// content's leading strings are its `text`.
public func del<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("del", content())
}

/// A `mark` element (`el`, tag `mark`): inline, black on yellow, marked content. Its
/// content's leading strings are its `text`.
public func mark<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("mark", content())
}

/// A `table` element (`el`, tag `table`): a table of `thead`, `tbody` and `tr` rows, with
/// the terminal's hairlines. Its content's leading strings are its `text`.
public func table<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("table", content())
}

/// A `thead` element (`el`, tag `thead`): the header rows of a `table`. Its content's
/// leading strings are its `text`.
public func thead<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("thead", content())
}

/// A `tbody` element (`el`, tag `tbody`): the body rows of a `table`. Its content's
/// leading strings are its `text`.
public func tbody<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("tbody", content())
}

/// A `tr` element (`el`, tag `tr`): a row of a `table`, its cells `th` and `td`; a row
/// with a `click` act tints on hover. Its content's leading strings are its `text`.
public func tr<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("tr", content())
}

/// A `th` element (`el`, tag `th`): a header cell of a `table`, read as a column header.
/// Its content's leading strings are its `text`.
public func th<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("th", content())
}

/// A `td` element (`el`, tag `td`): a cell of a `table`. Its content's leading strings
/// are its `text`.
public func td<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("td", content())
}

/// A `label` element (`el`, tag `label`): the label of the controls inside it: a click on
/// it flips its first control. Its content's leading strings are its `text`.
public func label<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("label", content())
}

/// A `button` element (`el`, tag `button`): a button, drawn as the `button` kind is;
/// classes `primary`, `quiet`, `danger` and `sm` pick its look. It sends nothing until it
/// is given an act or a handler, and inside a `form` its `action` events carry the form's
/// values. Its content's leading strings are its `text`.
public func button<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("button", content())
}

/// A `form` element (`el`, tag `form`): drawn as a `div`: the controls inside it, and not
/// inside a nested `form`, are its radio groups and its values, which every event from a
/// node inside it carries. Its content's leading strings are its `text`.
public func form<Action>(@ElBuilder<Action> content: () -> ElContent<Action>)
  -> El<Action>
{
  El("form", content())
}

/// A `hr` element (`el`, tag `hr`): a horizontal rule, which holds no text and no
/// children.
public func hr<Action>() -> El<Action> {
  El("hr", ElContent(parts: []))
}

/// A checkbox or a radio (`el`, tag `input`) of `type`, named `name` in its form's values
/// and its radio group, with the value `value` it reports in `change` and in the values
/// (`"on"` when it has none). It takes no text and no children: put it inside a `label`
/// beside its text,
/// `label { input(type: .checkbox, name: "notify"); span { "Notify me" } }`.
public func input<Action>(type: ElType, name: String? = nil, value: String? = nil)
  -> ElInput<Action>
{
  ElInput(type: type, name: name, value: value)
}
