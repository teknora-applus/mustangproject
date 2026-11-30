/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.format;

import java.lang.reflect.Field;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.TreeSet;

/**
 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Vergleicht zwei Modellobjekte des Zwischenformats Feld fuer Feld
 * (Reflection, unabhaengig vom {@link InternXmlCodec}) und liefert die Abweichungen als lesbare
 * Pfade. Dient als Nachweis, dass ein pflegbares Mapping dasselbe Ergebnis liefert wie der
 * bisherige Java-Code. BigDecimal wird skalengenau verglichen (1.0 != 1.00), weil die Skala
 * bis in das erzeugte XML durchschlaegt.
 */
public final class InternDiff {

    private InternDiff() {
    }

    public static List<String> diff(Object a, Object b) {
        List<String> out = new ArrayList<>();
        compare("invoice", a, b, out);
        return out;
    }

    private static void compare(String path, Object a, Object b, List<String> out) {
        if (a == null || b == null) {
            if (a != b) {
                out.add(path + ": " + show(a) + " <> " + show(b));
            }
            return;
        }
        if (a.getClass() != b.getClass()) {
            out.add(path + ": Typ " + a.getClass().getSimpleName() + " <> " + b.getClass().getSimpleName());
            return;
        }
        if (a instanceof String || a instanceof Boolean || a instanceof LocalDate || a instanceof BigDecimal) {
            if (!a.equals(b)) {
                out.add(path + ": " + show(a) + " <> " + show(b));
            }
            return;
        }
        if (a instanceof String[]) {
            if (!Arrays.equals((String[]) a, (String[]) b)) {
                out.add(path + ": " + Arrays.toString((String[]) a) + " <> " + Arrays.toString((String[]) b));
            }
            return;
        }
        if (a instanceof List) {
            List<?> la = (List<?>) a;
            List<?> lb = (List<?>) b;
            if (la.size() != lb.size()) {
                out.add(path + ": Anzahl " + la.size() + " <> " + lb.size());
            }
            for (int i = 0; i < Math.min(la.size(), lb.size()); i++) {
                compare(path + "[" + (i + 1) + "]", la.get(i), lb.get(i), out);
            }
            return;
        }
        if (a instanceof Map) {
            Map<?, ?> ma = (Map<?, ?>) a;
            Map<?, ?> mb = (Map<?, ?>) b;
            TreeSet<String> keys = new TreeSet<>();
            ma.keySet().forEach(k -> keys.add(String.valueOf(k)));
            mb.keySet().forEach(k -> keys.add(String.valueOf(k)));
            for (String k : keys) {
                if (!Objects.equals(ma.get(k), mb.get(k)) || ma.containsKey(k) != mb.containsKey(k)) {
                    out.add(path + "[" + k + "]: " + show(ma.get(k)) + " <> " + show(mb.get(k)));
                }
            }
            return;
        }
        if (InternXmlCodec.isBean(a.getClass())) {
            for (Field f : InternXmlCodec.fields(a.getClass())) {
                try {
                    compare(path + "/" + f.getName(), f.get(a), f.get(b), out);
                } catch (IllegalAccessException ex) {
                    out.add(path + "/" + f.getName() + ": nicht lesbar");
                }
            }
            return;
        }
        if (!a.equals(b)) {
            out.add(path + ": " + show(a) + " <> " + show(b));
        }
    }

    private static String show(Object o) {
        return o == null ? "null" : "'" + o + "'";
    }
}
