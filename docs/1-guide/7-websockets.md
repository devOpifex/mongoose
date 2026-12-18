# Websockets

`websocket()` upgrades requests to `path` (default `/ws`) to a websocket
and runs R callbacks on its events. Each callback gets the client's
`Connection` first:

- `on_open(ws, req)`: the client connected; `req` is the upgrade `Request`.
- `on_message(ws, msg)`: a message arrived. `msg` is a `character` string for a text frame, a `raw` vector for a binary one.
- `on_close(ws)`: the client left. It is not called when the server itself stops.

Only `on_message` is required.

## Replying

`send(ws, msg)` sends to one client: a string sends a text frame, a `raw`
vector a binary one. It returns `FALSE`, invisibly, if the client is gone.

```r
app <- App(routes = routes) |>
  websocket(
    on_open = \(ws, req) cat("client", ws@id, "connected on", req@path, "\n"),
    on_message = \(ws, msg) send(ws, msg), # echo the message back
    on_close = \(ws) cat("client", ws@id, "disconnected\n")
  )
```

A `Connection` holds the client's id, not the connection itself, so it is
safe to keep one after the client leaves.

## Topics

Topics send one message to many clients.

- `subscribe(ws, topic)` adds a client to one or more topics.
- `unsubscribe(ws, topic)` removes it. Clients leave all their topics when they disconnect.
- `publish(x, topic, msg)` sends to every subscriber, the sender included, and returns how many clients it reached.

`x` is a `Connection` in a websocket callback, or `req@server` in a route
handler, so plain HTTP requests can broadcast too:

```r
routes <- Routes() |>
  POST("/announce", \(req) {
    n <- publish(req@server, "chat", rawToChar(req@body))
    Response(paste("sent to", n, "clients"))
  })

app <- App(routes = routes) |>
  websocket(
    on_open = \(ws, req) subscribe(ws, "chat"),
    on_message = \(ws, msg) publish(ws, "chat", msg)
  )
```

## In the browser

```js
const ws = new WebSocket(`ws://${location.host}/ws`);
ws.onmessage = (e) => console.log(e.data);
ws.onopen = () => ws.send("hello");
```

See also: [websocket](../reference/websocket.html),
[Connection](../reference/Connection.html), [send](../reference/send.html),
[subscribe](../reference/subscribe.html),
[unsubscribe](../reference/unsubscribe.html),
[publish](../reference/publish.html), and the
[chat example](../2-examples/3-chat.md).
