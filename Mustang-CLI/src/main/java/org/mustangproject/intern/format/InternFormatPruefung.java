/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.format;

import java.lang.reflect.Field;
import java.lang.reflect.ParameterizedType;
import java.lang.reflect.Type;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.mustangproject.intern.model.InternInvoice;

/**
 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Selbstpruefung des Zwischenformats V3: erzeugt Rechnungen, in
 * denen JEDES Feld des Modells gesetzt ist (auch Sonderzeichen, Leerstrings, Skalen, null-Objekte),
 * schreibt sie mit {@link InternXmlCodec}, liest sie zurueck und vergleicht mit {@link InternDiff}.
 */
public final class InternFormatPruefung {

    private int zaehler;
    private final boolean variante;

    private InternFormatPruefung(boolean variante) {
        this.variante = variante;
    }

    /** Liefert die Abweichungen (leer = verlustfrei) fuer zwei voll befuellte Varianten. */
    public static List<String> pruefeRundreise() throws Exception {
        List<String> fehler = new ArrayList<>();
        for (boolean variante : new boolean[] {false, true}) {
            InternInvoice original = new InternFormatPruefung(variante).voll();
            if (variante) {
                original.setManualDeliveryAddress(null);
            }
            String xml = InternXmlCodec.write(original);
            InternInvoice zurueck = InternXmlCodec.read(xml);
            for (String d : InternDiff.diff(original, zurueck)) {
                fehler.add("Variante " + (variante ? "B" : "A") + ": " + d);
            }
            if (!xml.equals(InternXmlCodec.write(zurueck))) {
                fehler.add("Variante " + (variante ? "B" : "A") + ": zweites Schreiben weicht ab");
            }
        }
        return fehler;
    }

    private InternInvoice voll() throws Exception {
        InternInvoice inv = new InternInvoice();
        fuelle(inv);
        return inv;
    }

    private void fuelle(Object bean) throws Exception {
        for (Field f : InternXmlCodec.fields(bean.getClass())) {
            f.set(bean, wert(f.getGenericType(), f.getName()));
        }
    }

    private Object wert(Type type, String name) throws Exception {
        zaehler++;
        Class<?> raw = type instanceof Class ? (Class<?>) type : (Class<?>) ((ParameterizedType) type).getRawType();
        if (raw == String.class) {
            switch (zaehler % 4) {
                case 0: return variante ? "" : name + zaehler;
                case 1: return " " + name + " mit Rand ";
                case 2: return "Umlaute äöüß & <tag> \"x\" 'y'\nZeile 2";
                default: return name + "-" + zaehler;
            }
        }
        if (raw == BigDecimal.class) {
            return variante ? new BigDecimal("-0.10") : new BigDecimal(zaehler + ".4500");
        }
        if (raw == LocalDate.class) {
            return LocalDate.of(2026, 1 + zaehler % 12, 1 + zaehler % 28);
        }
        if (raw == Boolean.class || raw == boolean.class) {
            return (zaehler % 2 == 0) ^ variante;
        }
        if (raw == String[].class) {
            return new String[] {"DE0210" + zaehler, variante ? null : "BIC" + zaehler};
        }
        if (List.class.isAssignableFrom(raw)) {
            Type elem = ((ParameterizedType) type).getActualTypeArguments()[0];
            List<Object> l = new ArrayList<>();
            for (int i = 0; i < 2; i++) {
                l.add(wert(elem, name));
            }
            return l;
        }
        if (Map.class.isAssignableFrom(raw)) {
            Map<String, String> m = new HashMap<>();
            m.put("SCHLUESSEL_" + zaehler, "Wert " + zaehler);
            m.put("ZWEITER", variante ? "" : "x & y");
            return m;
        }
        if (InternXmlCodec.isBean(raw)) {
            Object b = raw.getDeclaredConstructor().newInstance();
            fuelle(b);
            return b;
        }
        throw new IllegalStateException("Selbstpruefung: Typ nicht abgedeckt: " + type);
    }
}
