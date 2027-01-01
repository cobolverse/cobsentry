// SPDX-License-Identifier: MIT
// Linked exclusively into faultdrive. Abort on any unexpected submission.
#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>

static int mode(const char *name) {
    char *setting = getenv("CS_MODE");
    return setting && !strcmp(name, setting);
}

ssize_t __wrap_getrandom(void *dst, size_t width, unsigned flags) {
    if (mode("none") || flags != GRND_NONBLOCK || width != 16) abort();
    if (mode("short")) return 3;
    if (mode("fail")) { errno=EAGAIN; return -1; }
    memset(dst,mode("ones") ? 255 : 0,width);
    return (ssize_t)width;
}

int __wrap_CSCLOCK(const char *kind, char *utc, char *tick) {
    static int readings, times;
    if (mode("none")) abort();
    if (*kind=='R') {
        times++;
        if (mode("first") || (times==2 && mode("second"))) return -1;
        memcpy(utc, times%2 ? "2027-01-01T23:59:59.999Z" :
                              "2027-01-02T00:00:00.000Z",24);
    } else {
        char buf[19];
        if (mode("mono") || (++readings==2 && mode("arm"))) return -1;
        snprintf(buf,sizeof buf,"%018d",readings);
        memcpy(tick,buf,18);
    }
    return 0;
}

int __wrap_CSPOST(const char *endpoint,const char *key,const int *timeout,
                  const char *body,const int *length,int *status,
                  char *limits,int *used,char *retry) {
    static int count;
    const char quota[] = "0.005:error:project";
    if (!(mode("model") || mode("arm") || mode("zeros") || mode("ones"))) abort();
    if (*timeout!=1000 || *length<1 || !*endpoint || *key!='a' ||
        !memmem(body,*length,"2027-01-01T23:59:59.999Z",24) ||
        !memmem(body,*length,"2027-01-02T00:00:00.000Z",24)) abort();
    memset(retry,' ',18);
    *used = 0;
    count++;
    if ((mode("model") && count%4==0) || mode("arm")) {
        *status=429;
        *used=sizeof quota-1;
        memcpy(limits,quota,*used);
    } else if (mode("model") && count%4==2) {
        *status=0;
        return 1;
    } else *status = mode("model") && count%4==3 ? 403 : 200;
    return 0;
}
