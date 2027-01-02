// SPDX-License-Identifier: MIT
// Test trust root only. The production adapter retains its verification policy.
#include <curl/curl.h>
#include <stdlib.h>

extern CURL *__real_curl_easy_init(void);
CURL *__wrap_curl_easy_init(void) {
    CURL *handle = __real_curl_easy_init();
    const char *root = getenv("CS_TRUST");
    if (!handle || !root || curl_easy_setopt(handle,CURLOPT_CAINFO,root) != CURLE_OK)
        abort();
    return handle;
}
