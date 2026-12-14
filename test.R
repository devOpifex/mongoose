# Manual test server.
#
#   Rscript test.R            (or source("test.R") from an R session)
#   Ctrl+C stops the server.
#
#   curl localhost:3000/hello
#   curl -X POST -d 'hi there' localhost:3000/echo
#   curl -i localhost:3000/json
#   curl -i localhost:3000/cookies         # two Set-Cookie headers
#   curl -i localhost:3000/empty           # 204, no Content-Type
#   curl -i localhost:3000/redirect        # 301 to /hello
#   curl localhost:3000/users/42
#   curl -i localhost:3000/error
#   curl -i localhost:3000/not-response    # 500: handler returned a string
#   curl -i localhost:3000/nope            # 404
#   curl -i localhost:3000/static/app.css  # dev/www/static/app.css
#   curl -i localhost:3000/static/         # dev/www/static/index.html
#   websocat ws://localhost:3000/ws        # type a line: echoed back
#
# The step comments say from which step of PLAN.md each route works.

pkgload::load_all(quiet = TRUE)

routes <- Routes() |>
  # step 3: plain string -> 200 text/plain
  get("/hello", \(req) Response("Hello from R!")) |>
  # step 4: request body echoed back
  post("/echo", \(req) Response(req$body)) |>
  # step 4: request details
  get("/whoami", \(req) {
    Response(paste("You sent", req$method, req$path, "with query", req$query))
  }) |>
  # step 5: custom status + headers
  get("/json", \(req) {
    Response(
      '{"ok":true}',
      status = 201L,
      headers = c("Content-Type" = "application/json")
    )
  }) |>
  # step 5: raw body
  get("/bytes", \(req) Response(as.raw(c(0x48, 0x69, 0x0a)))) |>
  # step 6: path parameters
  get("/users/:id", \(req) Response(paste("User", req$params$id))) |>
  # repeated header names are all sent
  get("/cookies", \(req) {
    Response(
      "cookies set",
      headers = c("Set-Cookie" = "a=1", "Set-Cookie" = "b=2")
    )
  }) |>
  # empty body: no default Content-Type
  get("/empty", \(req) Response(status = 204L)) |>
  get("/redirect", \(req) {
    Response(status = 301L, headers = c(Location = "/hello"))
  }) |>
  # step 3: R error -> 500, server keeps running
  get("/error", \(req) stop("boom")) |>
  # not a Response -> 500, server keeps running
  get("/not-response", \(req) "plain string")

app <- App(routes = routes) |>
  # /static/... is served from dev/www/static/...
  static("dev/www") |>
  websocket(
    on_open = \(ws, req) message("websocket ", ws@id, " open on ", req$path),
    on_message = \(ws, msg) send(ws, msg), # echo
    on_close = \(ws) message("websocket ", ws@id, " closed")
  )

run(app, port = 3000L)
