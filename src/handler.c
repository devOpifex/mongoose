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
  SEXP call = PROTECT(Rf_lang2(rq->route->handler, R_NilValue));  // req: step 4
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
  UNPROTECT(2);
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
