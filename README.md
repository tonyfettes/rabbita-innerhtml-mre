# rabbita innerHTML morph MRE

Two composable bugs in `moonbit-community/rabbita` (present in 0.13.1 through
0.14.2, `internal/runtime`):

1. **DOM desync**: children are diffed positionally. When the element at one
   child index changes from a children-bearing element to one carrying
   `Attrs::inner_html` (same tag), `diff_node` morphs it in place:
   `diff_props` assigns `el.innerHTML`, which silently deletes the real
   children the `INode` tree still tracks, and `diff_children` then removes a
   tracked child that is no longer there —
   `NotFoundError: Failed to execute 'removeChild' on 'Node'`.
2. **Permanent freeze**: the exception unwinds out of the
   `requestAnimationFrame` callback in `Sandbox::flush` before
   `paint_scheduled` is reset, so every later `flush()` is a no-op. Rendering
   never runs again, while `drain_message` keeps processing messages — the
   app looks frozen but clicks still run `update` and commands underneath.

## Reproduce

```sh
moon build --target js
python3 -m http.server 8742   # then open http://127.0.0.1:8742/
```

1. The page shows a ticking counter (one tick per second).
2. Click **"Toggle the slot (crashes the diff)"**.
3. Console: `Uncaught NotFoundError: Failed to execute 'removeChild' on
   'Node': The node to be removed is not a child of this node.`
4. The counter never moves again — the render loop is dead. The model keeps
   ticking underneath: click the button again and nothing visible happens,
   but the state still flips (add a `console.log` in `update` to see it).

## Expected

Either the morph applies cleanly, or at worst one frame is lost — the app
must keep rendering.

## Suggested fix

- `diff_node`: treat a change in `innerHTML` presence/value like a tag
  change — replace the element instead of morphing it
  (`props1.props.get("innerHTML") != props2.props.get("innerHTML")`).
- `Sandbox::flush` / `drain_message`: contain exceptions (JS-level
  try/catch), always reset `paint_scheduled` / `drain_scheduled`, and
  recover from a failed diff by rebuilding the tree from the current view
  instead of freezing forever.

Found in the wild: deleting a workspace in the OpenSeek desktop shrank a
sidebar list, which lined up a text span with an icon span
(`Attrs::inner_html`) at the same child index — every deletion froze the
whole app.
