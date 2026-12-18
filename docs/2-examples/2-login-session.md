# Login session

A login form that starts a cookie session. Middleware guards everything
under `/account`: it looks the session up and passes the user on with
`set_local()`, or redirects to the login page.

```r
library(mongoose)

sessions <- new.env()

html <- c("Content-Type" = "text/html; charset=utf-8")

login_form <- '<!DOCTYPE html>
<html><body>
  <form action="/login" method="post">
    <input name="user" placeholder="Name">
    <button type="submit">Log in</button>
  </form>
</body></html>'

routes <- Routes() |>
  GET("/", \(req) Response(login_form, headers = html)) |>
  POST("/login", \(req) {
    user <- parse_urlencoded(req)$user
    token <- paste(sample(c(letters, 0:9), 32, TRUE), collapse = "")
    sessions[[token]] <- user
    Response(status = 303L, headers = c(Location = "/account")) |>
      set_cookie("session", token, path = "/", http_only = TRUE)
  }) |>
  GET("/account", \(req) {
    Response(paste("Hello,", req@locals$user))
  }) |>
  GET("/account/logout", \(req) {
    rm(list = req@cookies$session, envir = sessions)
    Response(status = 303L, headers = c(Location = "/")) |>
      set_cookie("session", path = "/", max_age = 0)
  })

app <- App(routes = routes) |>
  middleware(\(req) {
    token <- req@cookies$session
    user <- if (!is.null(token)) sessions[[token]]
    if (is.null(user)) {
      return(Response(status = 303L, headers = c(Location = "/")))
    }
    set_local(req, "user", user)
  }, path = "/account")

run(app, port = 3000L)
```

## Try it

Open http://127.0.0.1:3000/account: you are sent to the login form. Log in
and you land on `/account`. Visit `/account/logout` to end the session.

With curl, keeping cookies in a jar:

```sh
curl -c jar -d user=ada http://127.0.0.1:3000/login
curl -b jar http://127.0.0.1:3000/account
# Hello, ada
```

`sample()` is fine for a demo, not for real session tokens: use a
cryptographic source such as `openssl::rand_bytes()`.

See also: [Cookies](../1-guide/4-cookies.md),
[Middleware](../1-guide/5-middleware.md).
