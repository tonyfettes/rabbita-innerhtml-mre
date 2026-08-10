// MRE: morphing a children-bearing element into an `inner_html` element
// desyncs rabbita's tracked tree from the real DOM, and the resulting diff
// exception permanently stops rendering while the update loop stays alive.
//
// Children are diffed positionally. When the element at one child index
// changes from `span("plain text")` to a span carrying
// `Attrs::inner_html(...)` — same tag, so it is morphed in place —
// `diff_props` assigns `el.innerHTML`, which silently deletes the real text
// node the INode tree still tracks. `diff_children` then removes that
// tracked child from the element and the DOM throws
// "NotFoundError: The node to be removed is not a child of this node".
//
// The exception unwinds out of the requestAnimationFrame callback in
// `Sandbox::flush` before `paint_scheduled` is reset, so every later
// `flush()` is a no-op: the page freezes on the last painted frame forever.
// `drain_message` keeps working, so clicks still run `update` — the ticker
// below keeps counting in the model while the screen never changes again.

///|
priv enum Msg {
  Toggle
  Tick
}

///|
priv struct Model {
  swapped : Bool
  ticks : Int
} derive(Eq)

///|
#warnings("-alert_xss_vulnerable")
fn icon_span() -> @html.Html {
  @html.span(
    attrs=@html.Attrs::build().inner_html("<b>icon</b>"),
    ([] : Array[@html.Html]),
  )
}

///|
fn view(emit : @rabbita.Emit[Msg], model : Model) -> @html.Html {
  // The slot at one fixed child index: a text-bearing span before the
  // toggle, an innerHTML-bearing span after it. Same tag, so the diff
  // morphs in place — and crashes.
  let slot : @html.Html = if model.swapped {
    icon_span()
  } else {
    @html.span("plain text")
  }
  @html.div([
    @html.h1("rabbita innerHTML morph MRE"),
    @html.div(
      "Ticks: \{model.ticks} — this counter freezes after the crash, " +
      "while the model keeps counting underneath.",
    ),
    @html.button(on_click=emit(Toggle), "Toggle the slot (crashes the diff)"),
    slot,
  ])
}

///|
fn app() -> @rabbita.Val[@html.Html] {
  let (model, emit) = @rabbita.create_state_with_init(
    init=fn(_emit) { ({ swapped: false, ticks: 0 }, @rabbita.none) },
    update=fn(model : Model, msg : Msg, _emit) {
      match msg {
        Toggle => ({ ..model, swapped: !model.swapped }, @rabbita.none)
        Tick => ({ ..model, ticks: model.ticks + 1 }, @rabbita.none)
      }
    },
    subscriptions=fn(_model, emit) { @sub.every(1000, emit(Tick)) },
  )
  model.view(model => view(emit, model))
}

///|
fn main {
  @rabbita.new(app).mount("app")
}
