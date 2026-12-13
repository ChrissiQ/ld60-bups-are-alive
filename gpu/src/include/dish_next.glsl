// DN(d, word): word DN_* of dish row d in DNEXT (a kernel that uses it binds DNEXT).

#define DN(d, w) DNEXT[(d) * DN_WORDS + (w)]
