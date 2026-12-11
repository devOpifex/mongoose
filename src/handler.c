#include <string.h>
#include "handler.h"

// First route whose method and path match wins; NULL if none
static const route_t *find_route(const app_t *app, struct mg_http_message *hm) {
  for (int i = 0; i < app->n_routes; i++) {
    const route_t *r = &app->routes[i];
    int method_ok = strcmp(r->method, "ALL") == 0 ||
                    mg_strcmp(hm->method, mg_str(r->method)) == 0;
    if (method_ok && mg_match(hm->uri, mg_str(r->path), NULL)) {
      return r;
    }
  }
  return NULL;
}

// Protect the CHARSXP before ScalarString allocates
static SEXP mkstr(struct mg_str s) {
  SEXP ch = PROTECT(Rf_mkCharLenCE(s.buf, (int) s.len, CE_UTF8));
  SEXP out = Rf_ScalarString(ch);
  UNPROTECT(1);
  return out;
}

// req = list(method, path, query, headers = named chr, body)
static SEXP build_request(struct mg_http_message *hm) {
  int n = 0;
  while (n < MG_MAX_HTTP_HEADERS && hm->headers[n].name.len > 0) {
    n++;
  }

  SEXP hvals = PROTECT(Rf_allocVector(STRSXP, n));
  SEXP hnames = PROTECT(Rf_allocVector(STRSXP, n));
  for (int i = 0; i < n; i++) {
    struct mg_http_header *h = &hm->headers[i];
    SET_STRING_ELT(hvals, i, Rf_mkCharLenCE(h->value.buf, (int) h->value.len, CE_UTF8));
    SET_STRING_ELT(hnames, i, Rf_mkCharLenCE(h->name.buf, (int) h->name.len, CE_UTF8));
  }
  Rf_setAttrib(hvals, R_NamesSymbol, hnames);

  const char *names[] = {"method", "path", "query", "headers", "body", ""};
  SEXP req = PROTECT(Rf_mkNamed(VECSXP, names));
  SET_VECTOR_ELT(req, 0, mkstr(hm->method));
  SET_VECTOR_ELT(req, 1, mkstr(hm->uri));
  SET_VECTOR_ELT(req, 2, mkstr(hm->query));
  SET_VECTOR_ELT(req, 3, hvals);
  SET_VECTOR_ELT(req, 4, mkstr(hm->body));
  UNPROTECT(3);
  return req;
}

typedef struct {
  struct mg_connection *c;
  struct mg_http_message *hm;
  const route_t *route;
} request_t;

// Runs under R_ToplevelExec: an R error (or interrupt) anywhere in here
// lands back in ev_handler as FALSE instead of jumping out of mongoose.
// mg_http_reply is the last call, so a reply is never sent twice.
static void handle_request(void *data) {
  request_t *rq = (request_t *) data;

  // The R wrapper (wrap_handler) guarantees list(status, headers, body = raw)
  SEXP req = PROTECT(build_request(rq->hm));
  SEXP call = PROTECT(Rf_lang2(rq->route->handler, req));
  SEXP res = PROTECT(Rf_eval(call, R_GlobalEnv));
  if (TYPEOF(res) != VECSXP || Rf_length(res) != 3 ||
      !Rf_isString(VECTOR_ELT(res, 1)) || TYPEOF(VECTOR_ELT(res, 2)) != RAWSXP) {
    Rf_error("invalid response");
  }

  int status = Rf_asInteger(VECTOR_ELT(res, 0));
  const char *headers = CHAR(STRING_ELT(VECTOR_ELT(res, 1), 0));
  SEXP body = VECTOR_ELT(res, 2);
  // %.*s copies exactly len bytes, NULs included; mg_http_reply sets Content-Length
  mg_http_reply(rq->c, status, headers, "%.*s", (int) XLENGTH(body),
                (const char *) RAW(body));
  UNPROTECT(3);
}

void ev_handler(struct mg_connection *c, int ev, void *ev_data) {
  if (ev != MG_EV_HTTP_MSG) {
    return;
  }

  server_t *srv = (server_t *) c->fn_data;
  struct mg_http_message *hm = (struct mg_http_message *) ev_data;

  const route_t *route = find_route(&srv->app, hm);
  if (route == NULL) {
    mg_http_reply(c, 404, "", "Not found\n");
    return;
  }

  request_t rq = {c, hm, route};
  if (!R_ToplevelExec(handle_request, &rq)) {
    mg_http_reply(c, 500, "", "Internal server error\n");
  }
}
