# Chat

A chat room over websockets. Every client subscribes to the `chat` topic
and messages are published to it. A plain HTTP route broadcasts too,
through `req@server`.

```r
library(mongoose)

html <- c("Content-Type" = "text/html; charset=utf-8")

page <- '<!DOCTYPE html>
<html><body>
  <ul id="log"></ul>
  <input id="msg" placeholder="Say something"><button id="send">Send</button>
  <script>
    const ws = new WebSocket(`ws://${location.host}/ws`);
    const log = document.getElementById("log");
    ws.onmessage = (e) => {
      const li = document.createElement("li");
      li.textContent = e.data;
      log.appendChild(li);
    };
    document.getElementById("send").onclick = () => {
      const input = document.getElementById("msg");
      ws.send(input.value);
      input.value = "";
    };
  </script>
</body></html>'

routes <- Routes() |>
  GET("/", \(req) Response(page, headers = html)) |>
  POST("/announce", \(req) {
    n <- publish(req@server, "chat", paste("[server]", rawToChar(req@body)))
    Response(paste("sent to", n, "clients"))
  })

app <- App(routes = routes) |>
  websocket(
    on_open = \(ws, req) {
      subscribe(ws, "chat")
      publish(ws, "chat", sprintf("client %s joined", ws@id))
    },
    on_message = \(ws, msg) publish(ws, "chat", sprintf("%s: %s", ws@id, msg)),
    on_close = \(ws) publish(ws, "chat", sprintf("client %s left", ws@id))
  )

run(app, port = 3000L)
```

## Try it

Open http://127.0.0.1:3000 in two browser tabs and chat between them.
Then broadcast from a terminal:

```sh
curl -d 'Server restarts in 5 minutes' http://127.0.0.1:3000/announce
# sent to 2 clients
```

See also: [Websockets](../1-guide/7-websockets.md).
