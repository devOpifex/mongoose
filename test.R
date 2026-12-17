pkgload::load_all(quiet = TRUE)
library(htmltools)

mirai::daemons(4L)

routes <- Routes() |>
  GET("/slow", \(req) {
    mirai::mirai({
      Sys.sleep(5L)
      mongoose::Response("5 seconds")
    })
  }) |>
  GET("/quick", \(req) Response("Instant")) |>
  GET("/hello", \(req) Response("Hello from R!")) |>
  POST("/echo", \(req) Response(req$body)) |>
  # htmltools: tags are rendered by Response(), and a full document gets its
  # htmlDependencies in <head> (here app.css, inlined)
  GET("/form", \(req) {
    css <- htmlDependency(
      "app",
      "1.0.0",
      src = c(file = normalizePath("dev/www/static")),
      stylesheet = "app.css"
    )
    Response(
      tags$html(
        tags$body(
          css,
          tags$h1("Upload"),
          tags$form(
            action = "/multipart",
            method = "post",
            enctype = "multipart/form-data",
            tags$label("Name", tags$input(type = "text", name = "name")),
            tags$br(),
            tags$label("File", tags$input(type = "file", name = "file")),
            tags$br(),
            tags$button(type = "submit", "Send")
          ),
          tags$h1("No file"),
          tags$form(
            action = "/urlencoded",
            method = "post",
            tags$label("Name", tags$input(type = "text", name = "name")),
            tags$br(),
            tags$button(type = "submit", "Send")
          )
        )
      )
    )
  }) |>
  POST("/multipart", \(req) {
    form <- parse_multipart(req)
    Response(tags$pre(paste(capture.output(str(form)), collapse = "\n")))
  }) |>
  POST("/urlencoded", \(req) {
    Response(paste(capture.output(str(parse_urlencoded(req))), collapse = "\n"))
  }) |>
  GET("/whoami", \(req) {
    Response(paste("You sent", req$method, req$path, "with query", req$query))
  }) |>
  GET("/json", \(req) {
    Response(
      '{"ok":true}',
      status = 201L,
      headers = c("Content-Type" = "application/json")
    )
  }) |>
  # step 5: raw body
  GET("/bytes", \(req) Response(as.raw(c(0x48, 0x69, 0x0a)))) |>
  # step 6: path parameters
  GET("/users/:id", \(req) Response(paste("User", req$params$id))) |>
  # cookies: set_cookie() adds one Set-Cookie header per call
  GET("/cookies", \(req) {
    Response("cookies set") |>
      set_cookie("a", "1", path = "/", http_only = TRUE) |>
      set_cookie("b", "hello world; x", max_age = 3600)
  }) |>
  # parse_cookies() reads them back, values decoded
  GET("/cookies/read", \(req) {
    Response(paste(capture.output(str(parse_cookies(req))), collapse = "\n"))
  }) |>
  # a counter kept in the browser: reload to see it go up
  GET("/visits", \(req) {
    n <- as.integer(parse_cookies(req)$visits %||% "0") + 1L
    Response(paste("Visit number", n)) |>
      set_cookie("visits", as.character(n), path = "/", max_age = 86400)
  }) |>
  # max_age = 0 deletes a cookie
  GET("/visits/reset", \(req) {
    Response("Counter reset") |>
      set_cookie("visits", path = "/", max_age = 0)
  }) |>
  # empty body: no default Content-Type
  GET("/empty", \(req) Response(status = 204L)) |>
  GET("/redirect", \(req) {
    Response(status = 301L, headers = c(Location = "/hello"))
  }) |>
  # step 3: R error -> 500, server keeps running
  GET("/error", \(req) stop("boom")) |>
  # not a Response -> 500, server keeps running
  GET("/not-response", \(req) "plain string") |>
  # set by the middleware below
  GET("/me", \(req) Response(req$user)) |>
  # publish to websocket topic "chat" from HTTP
  POST("/broadcast", \(req) {
    n <- publish(req$server, "chat", rawToChar(req$body))
    Response(paste("sent to", n, "\n"))
  })

app <- App(routes = routes) |>
  # /static/... is served from dev/www/static/...
  static("dev/www") |>
  # middleware: run before matched routes, in order
  middleware(\(req) {
    cat(req$method, req$path, "\n")
    NULL
  }) |>
  middleware(\(req) {
    if (is.na(req$headers["x-token"])) Response("Unauthorized", 401L)
  }, path = "/users") |>
  middleware(\(req) {
    req$user <- "alice"
    req
  }) |>
  # async middleware
  middleware(\(req) mirai::mirai(NULL), path = "/slow") |>
  websocket(
    on_open = \(ws, req) {
      message("websocket ", ws@id, " open on ", req$path)
      subscribe(ws, "chat")
    },
    on_message = \(ws, msg) publish(ws, "chat", msg), # everyone in "chat"
    on_close = \(ws) message("websocket ", ws@id, " closed")
  ) |>
  on_stop(\() {
    cat("Cleaning up\n")
    mirai::daemons(0L)
  })

run(app, port = 3000L)
