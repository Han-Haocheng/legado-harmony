package com.jayway.jsonpath;

import java.util.EnumSet;
import java.util.Set;

/** 边界替身：Configuration.builder().options(...).build()（Jayway 最小配置面）。 */
public class Configuration {
    private final Set<Option> options;

    Configuration(Set<Option> options) {
        this.options = options;
    }

    public boolean hasOption(Option option) {
        return options.contains(option);
    }

    public static Builder builder() {
        return new Builder();
    }

    public static class Builder {
        private final Set<Option> options = EnumSet.noneOf(Option.class);

        public Builder options(Option... values) {
            for (Option value : values) {
                if (value != null) options.add(value);
            }
            return this;
        }

        public Configuration build() {
            return new Configuration(options);
        }
    }
}
