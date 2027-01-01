package com.jayway.jsonpath;

/** 边界替身：JsonPath.using(configuration) → ParseContext。 */
public class JsonPath {
    public static ParseContext using(Configuration configuration) {
        return new ParseContext(configuration);
    }
}
