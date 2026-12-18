# Cookies

## Reading

`req@cookies`, or `parse_cookies(req)`, returns the cookies the request
sent as a named `list` of strings, values percent-decoded. It is empty when
there are none, so a missing cookie is `NULL`.

## Setting

`set_cookie(response, name, value, ...)` adds a `Set-Cookie` header to a
`Response` and returns it, so calls chain, one per cookie. The value is
percent-encoded, so it may hold any character.

Attributes:

- `max_age`: lifetime in seconds; `0` deletes the cookie.
- `expires`: a `POSIXct` or `Date`.
- `path` and `domain`.
- `secure` and `http_only`: `TRUE` or `FALSE`.
- `same_site`: `"Lax"` (the default), `"Strict"` or `"None"`, which needs `secure = TRUE`.

## Example

```r
routes <- Routes() |>
  GET("/login", \(req) {
    Response("Logged in") |>
      set_cookie("session", "abc123", path = "/", http_only = TRUE) |>
      set_cookie("theme", "dark", max_age = 60 * 60 * 24 * 30)
  }) |>
  GET("/me", \(req) {
    cookies <- req@cookies
    if (is.null(cookies$session)) {
      return(Response("Not logged in", 401L))
    }
    Response(paste("Session", cookies$session, "theme", cookies$theme))
  }) |>
  GET("/logout", \(req) {
    Response("Logged out") |>
      set_cookie("session", path = "/", max_age = 0)
  })
```

See also: [cookies](../reference/cookies.html), and the
[login example](../2-examples/2-login-session.md).
