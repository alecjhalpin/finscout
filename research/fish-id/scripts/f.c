#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
typedef struct{uint64_t a,b;}K;
#define N (1u<<22)
static K*t;static int hx[256];
static int parse(const char*s,K*k){uint64_t v[2]={0,0};int n=0;for(int i=0;i<36;i++){char c=s[i];if(c=='-')continue;v[n>>4]=v[n>>4]<<4|hx[(unsigned char)c];n++;}k->a=v[0]|1ull<<63;k->b=v[1];return n==32;}
int main(int c,char**v){for(int i=0;i<10;i++)hx['0'+i]=i;for(int i=0;i<6;i++)hx['a'+i]=10+i;t=calloc(N,sizeof(K));char l[4096];FILE*f=fopen(v[1],"r");K k;long n=0;
while(fgets(l,4096,f)){parse(l,&k);uint32_t h=k.b&(N-1);while(t[h].a)h=(h+1)&(N-1);t[h]=k;n++;}fprintf(stderr,"keys %ld\n",n);
char*buf=malloc(1<<24);size_t have=0,r;while((r=fread(buf+have,1,(1<<24)-have,stdin))>0){have+=r;char*p=buf,*e=buf+have,*nl;while((nl=memchr(p,'\n',e-p))){char*q=memchr(p,'\t',nl-p);if(q)q=memchr(q+1,'\t',nl-q-1);if(q&&nl-q>38){parse(q+1,&k);uint32_t h=k.b&(N-1);while(t[h].a){if(t[h].a==k.a&&t[h].b==k.b){fwrite(p,1,nl-p+1,stdout);break;}h=(h+1)&(N-1);}}p=nl+1;}have=e-p;memmove(buf,p,have);}return 0;}
