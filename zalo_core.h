#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

typedef void (*zc_response_cb)(void *ctx, int32_t status, const uint8_t *body, size_t len);
typedef void (*zc_event_cb)(void *ctx, const char *json);

void *zc_start(const char *data_dir, bool read_receipts);
void zc_request(void *core, const char *method, const char *path_and_query, const char *content_type,
                const uint8_t *body, size_t len, zc_response_cb cb, void *ctx);
void zc_subscribe(void *core, zc_event_cb cb, void *ctx);
void zc_shutdown(void *core);
