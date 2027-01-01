// SPDX-License-Identifier: MIT
// Linux bindings for sentry-sdk. COBOL handles policy and envelope encoding.
#define _GNU_SOURCE
#include <curl/curl.h>
#include <errno.h>
#include <locale.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <time.h>

_Static_assert(sizeof(int)==4, "CSIOREC expects 32-bit COMP-5 integers");

static void unpack(char *out, const char *field, size_t n) {
    while (n && field[n-1]==' ') n--;
    memcpy(out,field,n);
    out[n]=0;
}

int CSENV(const char *key, char *field) {
    char name[33];
    unpack(name,key,32);
    const char *value=getenv(name);
    size_t n=value ? strnlen(value,2080) : 0;
    memset(field,' ',2079);
    if (n>2079 || (n && value[n-1]==' ')) return -1;
    if (n) memcpy(field,value,n);
    return 0;
}

int CSRANDOM(char *id) {
    unsigned char bytes[16];
    const char digits[]="0123456789abcdef";
    ssize_t n;
    do { n=getrandom(bytes,sizeof bytes,GRND_NONBLOCK); } while (n<0 && errno==EINTR);
    if (n!=sizeof bytes) return -1;
    bytes[6]=(bytes[6]&15)|64;
    bytes[8]=(bytes[8]&63)|128;
    for (unsigned i=0;i<16;i++) {
        id[i*2]=digits[bytes[i]>>4];
        id[i*2+1]=digits[bytes[i]&15];
    }
    explicit_bzero(bytes,sizeof bytes);
    return 0;
}

int CSCLOCK(const char *mode,char *utc,char *tick) {
    struct timespec now;
    struct tm tm;
    char buf[32];
    if (clock_gettime(*mode=='R'?CLOCK_REALTIME:CLOCK_MONOTONIC,&now)
        || now.tv_sec<0 || now.tv_sec>999999999999999LL) return -1;
    long ms=now.tv_nsec/1000000L;
    if (*mode=='R') {
        if (!gmtime_r(&now.tv_sec,&tm) ||
            strftime(buf,sizeof buf,"%Y-%m-%dT%H:%M:%S",&tm)!=19 ||
            snprintf(buf+19,sizeof buf-19,".%03ldZ",ms)!=5) return -1;
        memcpy(utc,buf,24);
    } else {
        if (snprintf(buf,sizeof buf,"%018lld",(long long)now.tv_sec*1000+ms)!=18) return -1;
        memcpy(tick,buf,18);
    }
    return 0;
}

struct headers {
    char *limits;
    int used;
    size_t retained;
    char retry[8193];
    int complete;
};

static size_t header(char *line,size_t width,size_t count,void *user) {
    size_t n=width*count;
    struct headers *h=user;
    if (n>=5 && !memcmp(line,"HTTP/",5)) {
        // Start fresh after informational responses.
        h->used=h->complete=h->retained=0;
        h->retry[0]=0;
    } else if ((n==2 && !memcmp(line,"\r\n",2)) || (n==1 && line[0]=='\n')) {
        h->complete=1;
    } else if (!h->complete && h->used>=0) {
        const char *colon=memchr(line,':',n);
        if (!colon) return n;
        size_t k=(size_t)(colon-line);
        int rate=k==20 && !strncasecmp(line,"X-Sentry-Rate-Limits",k);
        if (!rate && !(k==11 && !strncasecmp(line,"Retry-After",k))) return n;
        const char *a=colon+1,*b=line+n;
        while (a<b && (*a==' '||*a=='\t')) a++;
        while (a<b && strchr(" \r\n\t",b[-1])) b--;
        size_t m=(size_t)(b-a);
        h->retained+=m;
        if (h->retained>8192) {
            h->used=-1;
        } else if (rate && m) {
            if (h->used) h->limits[h->used++]=',';
            // At most 8192 bytes plus one separator per extra nonempty
            // line. Strip whitespace around delimiters, not inside tokens.
            for (const char *p=a;p<b;) {
                if (*p==' ' || *p=='\t') {
                    do { p++; } while (p<b && (*p==' ' || *p=='\t'));
                    if (p==b || !h->used || strchr(":,;",h->limits[h->used-1])
                        || strchr(":,;",*p)) continue;
                    h->limits[h->used++]=' ';
                } else h->limits[h->used++]=*p++;
            }
        } else if (!rate) {
            memcpy(h->retry,a,m);
            h->retry[m]=0;
        }
    }
    return n;
}

// strptime accepts partial and impossible dates. Require an exact HTTP
// date in one of RFC 9110's three forms after calendar normalization.
static int parse_http_date(const char *value,time_t now,time_t *stamp) {
    const char *const formats[]={
        "%a, %d %b %Y %H:%M:%S GMT",
        "%A, %d-%b-%y %H:%M:%S GMT",
        "%a %b %e %H:%M:%S %Y"
    };
    locale_t locale=newlocale(LC_TIME_MASK,"C",0);
    if (!locale) return 0;
    int valid=0;
    for (unsigned i=0;i<3;i++) {
        struct tm parsed={0},current={0};
        char buf[64];
        char *end=strptime_l(value,formats[i],&parsed,locale);
        if (!end || *end) continue;
        if (i==1) {
            if (!gmtime_r(&now,&current)) break;
            while (parsed.tm_year>current.tm_year+50) parsed.tm_year-=100;
            while (parsed.tm_year<=current.tm_year-50) parsed.tm_year+=100;
        }
        *stamp=timegm(&parsed);
        if (strftime_l(buf,sizeof buf,formats[i],&parsed,locale)
            && !strcmp(value,buf)) {
            valid=1;
            break;
        }
    }
    freelocale(locale);
    return valid;
}

static void retry_after(const char *s,char *out) {
    if (!*s) return;
    unsigned long long secs;
    if (strspn(s,"0123456789")==strlen(s)) {
        secs=strtoull(s,NULL,10);
    } else {
        time_t target,now=time(NULL);
        if (now<0 || !parse_http_date(s,now,&target)) return;
        secs=target>now ? (unsigned long long)(target-now) : 0;
    }
    char digits[24];
    snprintf(digits,sizeof digits,"%018llu",secs>999999999999999ULL ?
             999999999999999999ULL : secs*1000);
    memcpy(out,digits,18);
}

static size_t discard(char *data,size_t size,size_t count,void *user) {
    (void)data;
    (void)user;
    return size*count;
}

// -1 local failure, 1 incomplete transfer, 0 complete transfer.
int CSPOST(const char *endpoint,const char *key,const int *timeout,
           const char *body,const int *length,int *status,
           char *limits,int *used,char *retry) {
    char url[2049],auth[160];
    unpack(url,endpoint,2048);
    *status=*used=0;
    memset(retry,' ',18);
    if (*timeout<1 || *length<1 || *length>4096 ||
        !(curl_version_info(CURLVERSION_NOW)->features & CURL_VERSION_ASYNCHDNS))
        return -1;
    CURL *c=curl_easy_init();
    if (!c) return -1;
    int rc=-1;
    struct headers h={.limits=limits};
    snprintf(auth,sizeof auth,"X-Sentry-Auth: Sentry sentry_version=7, "
             "sentry_key=%.32s, sentry_client=cobsentry/1.0.0",key);
    struct curl_slist *list=curl_slist_append(NULL,auth);
    if (!list) goto done;
    struct curl_slist *more=curl_slist_append(list,"Content-Type: application/x-sentry-envelope");
    if (!more) goto done;
    list=more;
#define OPT(k,v) if (curl_easy_setopt(c,CURLOPT_##k,v)!=CURLE_OK) goto done
    OPT(URL,url);
    OPT(PROXY,"");
    OPT(NETRC,(long)CURL_NETRC_IGNORED);
    OPT(NOSIGNAL,1L);
    OPT(PROTOCOLS_STR,"https,http");
    OPT(FOLLOWLOCATION,0L);
    OPT(SSL_VERIFYPEER,1L);
    OPT(SSL_VERIFYHOST,2L);
    OPT(USERAGENT,"cobsentry/1.0.0");
    OPT(TIMEOUT_MS,(long)*timeout);
    OPT(HTTPHEADER,list);
    OPT(POSTFIELDS,body);
    OPT(POSTFIELDSIZE,(long)*length);
    OPT(WRITEFUNCTION,discard);
    OPT(HEADERFUNCTION,header);
    OPT(HEADERDATA,&h);
    CURLcode result=curl_easy_perform(c);
    long code=0;
    curl_easy_getinfo(c,CURLINFO_RESPONSE_CODE,&code);
    if (code>=200 && code<=999) *status=(int)code;
    *used=h.used;
    if (*status==429) retry_after(h.retry,retry);
    rc=result==CURLE_OK && *status ? 0:1;
done:
    curl_easy_cleanup(c);
    if (list) explicit_bzero(list->data,strlen(list->data));
    curl_slist_free_all(list);
    explicit_bzero(auth,sizeof auth);
    explicit_bzero(&h,sizeof h);
    return rc;
}
