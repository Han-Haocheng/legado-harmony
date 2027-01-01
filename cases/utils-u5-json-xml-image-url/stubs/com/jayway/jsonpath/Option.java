package com.jayway.jsonpath;

/** 边界替身：com.jayway.jsonpath.Option 只保留 UrlUtil 闭包用到的 SUPPRESS_EXCEPTIONS。 */
public enum Option {
    SUPPRESS_EXCEPTIONS,
    DEFAULT_PATH_LEAF_TO_NULL,
    ALWAYS_RETURN_LIST
}
