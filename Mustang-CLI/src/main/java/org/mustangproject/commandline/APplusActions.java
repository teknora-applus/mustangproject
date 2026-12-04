/*
 * This file is part of Featurepack E-Rechnung VT

 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.commandline;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStreamReader;
import java.util.HashMap;
import java.util.Map;

import org.mustangproject.applus.APplusInterface;
import org.mustangproject.ZUGFeRD.Profiles;
import org.mustangproject.ZUGFeRD.ZUGFeRDExporterFromA1;
import org.mustangproject.validator.ZUGFeRDValidator;
public class APplusActions {

	/** Praefix des Ergebnisses von MAPPING_ANWENDEN, wenn die Stufe fehlschlaegt (danach folgt die Meldung). */
	public static final String MAPPING_FEHLER = "#MAPPING-FEHLER#";



    /**
     * Parses an argument value from the command line.
     */
    private static String getArgValue(String[] args, String key) {
        for (int i = 0; i < args.length; i++) {
            if (args[i].equalsIgnoreCase(key) && i + 1 < args.length) {
                return args[i + 1];
            }
        }
        return null;
    }

	public static String handleGenerateFromXML(String[] args) throws Exception {
	    String result = null;

		// Parse required arguments for XML generation
	    String inputXML = getArgValue(args, "--input-xml");

	    Map<String, String> conversionKeys = new HashMap<String, String>();
	    for (int i = 0; i < args.length; i++) {
	        if (args[i].startsWith("---")) { // Prüfen, ob es ein Argument-Schlüssel ist
	            String key = args[i].substring(3).toUpperCase(); // Entfernt "---" und konvertiert in Großbuchstaben
	            if (i + 1 < args.length && !args[i + 1].startsWith("---")) {
	                String value = args[i + 1]; // Nimmt den nächsten Wert
	                conversionKeys.put(key, value); // Fügt Schlüssel-Wert in die Map ein
	                i++; // Überspringt den Wert
	            } else {
	                conversionKeys.put(key, ""); // Leeren Wert hinzufügen, falls kein Wert angegeben
	            }
	        }
	    }

	    String tempFilePath = null;
	    for (int i = 0; i < args.length - 1; i++) {
            if (args[i].equalsIgnoreCase("--temp-output-file")) {
            	tempFilePath = args[i + 1];
                break;
            }
        }

	    if (inputXML == null) {
	        System.err.println("Error: --input-xml parameter is required for 'GENERATE_FROM_XML'.");
	        System.exit(1);
	    }

	    StringBuilder content = new StringBuilder();
	    File inputFile = new File(inputXML);
	    try (BufferedReader fileReader = new BufferedReader(
	            new InputStreamReader(new FileInputStream(inputFile), "UTF-8"))) {
	       content = new StringBuilder();
	       String line;
	       while ((line = fileReader.readLine()) != null) {
	           content.append(line).append("\n");
	       }
	   }


	    result = APplusInterface.getErechnungXML(content.toString(), conversionKeys, tempFilePath);

	    return result;

	}

	/**
	 * Validiert eine bereits erzeugte E-Rechnung (XRechnung / ZUGFeRD) und gibt den
	 * Validierungsbericht als XML-String zurueck.
	 *
	 * Bewusst NICHT ueber "--action validate" geloest: die Standard-Action schreibt den
	 * Bericht nach System.out (vom Wrapper per inheritIO verschluckt) und ruft bei einer
	 * ungueltigen Rechnung System.exit(-1) auf, was im Wrapper zu einer RuntimeException
	 * fuehrt. Als Custom-Action liefern wir den Bericht regulaer zurueck; "ungueltig" ist
	 * ein Ergebnis, kein Fehler.
	 *
	 * @param args CLI-Argumente, erwartet --input-xml, optional --no-notices
	 * @return Validierungsbericht als XML (enthaelt &lt;summary status="valid|invalid"/&gt;)
	 */
	public static String handleValidate(String[] args) throws Exception {
	    String inputXML = getArgValue(args, "--input-xml");
	    if (inputXML == null) {
	        System.err.println("Error: --input-xml parameter is required for 'VALIDATE'.");
	        System.exit(1);
	    }

	    File inputFile = new File(inputXML);
	    if (!inputFile.exists()) {
	        System.err.println("Error: input file not found: " + inputXML);
	        System.exit(1);
	    }

	    ZUGFeRDValidator validator = new ZUGFeRDValidator();
	    for (String arg : args) {
	        if (arg.equalsIgnoreCase("--no-notices")) {
	            validator.disableNotices();
	            break;
	        }
	    }
	    // CUSTOM:TEK/MEB:19.11.2026: --peppol prueft PEPPOL-UBL zusaetzlich gegen die OpenPEPPOL-Regeln
	    for (String arg : args) {
	        if (arg.equalsIgnoreCase("--peppol")) {
	            validator.enablePeppolRules();
	            break;
	        }
	    }

	    // Kein System.exit bei ungueltiger Rechnung - der Bericht IST das Ergebnis.
	    return validator.validate(inputFile.getAbsolutePath());
	}

	/**
	 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Selbstpruefung Zwischenformat V3.
	 * Ohne Eingabe: verlustfreie Rundreise mit voll befuellten Rechnungen.
	 * Je --input-xml (mehrfach erlaubt, p2plus-Eingabe): bisheriger Java-Weg -> Zwischenformat
	 * schreiben/lesen -> Objektvergleich UND Vergleich der erzeugten E-Rechnung (direkt vs. ueber V3).
	 * Ergebnis als Text; "OK" in jeder Zeile = gleich.
	 */
	public static String handlePruefeZwischenformat(String[] args) throws Exception {
	    Map<String, String> conversionKeys = conversionKeys(args);
	    StringBuilder out = new StringBuilder();
	    java.util.List<String> rund = org.mustangproject.intern.format.InternFormatPruefung.pruefeRundreise();
	    final String nl = System.lineSeparator();
	    out.append(rund.isEmpty() ? "OK Rundreise voll befuellt (2 Varianten)" : "FEHLER Rundreise:").append(nl);
	    for (String f : rund) {
	        out.append("  ").append(f).append(nl);
	    }
	    for (int i = 0; i < args.length - 1; i++) {
	        if (!args[i].equalsIgnoreCase("--input-xml")) {
	            continue;
	        }
	        String datei = args[i + 1];
	        String content = new String(java.nio.file.Files.readAllBytes(new File(datei).toPath()), "UTF-8");
	        org.mustangproject.intern.model.InternInvoice direkt;
	        try {
	            direkt = new org.mustangproject.intern.worker.XMLInvoiceWorkerImpl().processInput(content, conversionKeys);
	        } catch (Exception ex) {
	            // Der bisherige Weg bricht ab - dann muss auch das Mapping abbrechen
	            boolean mappingBrichtAuch = false;
	            if (conversionKeys.containsKey("MAPPING1")) {
	                try {
	                    org.mustangproject.applus.APplusInterface.mappeAusgang1(content, conversionKeys);
	                } catch (Exception ex2) {
	                    mappingBrichtAuch = true;
	                }
	            }
	            out.append(mappingBrichtAuch ? "OK Abbruch beidseitig " : "FEHLER Java bricht ab ").append(datei)
	               .append(": ").append(ex).append(nl);
	            continue;
	        }
	        String v3 = org.mustangproject.intern.format.InternXmlCodec.write(direkt);
	        org.mustangproject.intern.model.InternInvoice zurueck = org.mustangproject.intern.format.InternXmlCodec.read(v3);
	        java.util.List<String> diff = org.mustangproject.intern.format.InternDiff.diff(direkt, zurueck);
	        String xmlDirekt = erzeuge(direkt, conversionKeys);
	        String xmlV3 = erzeuge(zurueck, conversionKeys);
	        boolean gleich = diff.isEmpty() && xmlDirekt.equals(xmlV3);
	        out.append(gleich ? "OK " : "FEHLER ").append(datei)
	           .append(" (Positionen ").append(direkt.getItems().size()).append(")").append(nl);
	        for (String d : diff) {
	            out.append("  ").append(d).append(nl);
	        }
	        if (!xmlDirekt.equals(xmlV3)) {
	            out.append("  E-Rechnung-XML weicht ab").append(nl);
	        }
	        if (xmlDirekt.startsWith("ABBRUCH")) {
	            out.append("  HINWEIS Erzeugung bricht ab (auch V2): ").append(xmlDirekt).append(nl);
	        }
	        // Schritt 2 per Mapping (---MAPPING2 datei|DEFAULT): Zwischenformat -> CII gegen den Java-Weg
	        if (conversionKeys.containsKey("MAPPING2")) {
	            String xmlMapping2;
	            try {
	                xmlMapping2 = org.mustangproject.applus.APplusInterface.mappeAusgang2(v3, conversionKeys);
	            } catch (Exception ex) {
	                xmlMapping2 = "ABBRUCH: " + ex.getMessage();
	            }
	            if (xmlDirekt.startsWith("ABBRUCH") || xmlMapping2.startsWith("ABBRUCH")) {
	                boolean beide = xmlDirekt.startsWith("ABBRUCH") && xmlMapping2.startsWith("ABBRUCH");
	                out.append(beide ? "OK Mapping2 Abbruch beidseitig " : "FEHLER Mapping2 ").append(datei).append(nl);
	                if (!beide) {
	                    out.append("  Java: ").append(xmlDirekt.startsWith("ABBRUCH") ? xmlDirekt : "erzeugt")
	                       .append(" / Mapping: ").append(xmlMapping2.startsWith("ABBRUCH") ? xmlMapping2 : "erzeugt").append(nl);
	                }
	            } else {
	                java.util.List<String> d2 = org.mustangproject.intern.format.XmlVergleich.vergleiche(xmlDirekt, xmlMapping2, 15);
	                out.append(d2.isEmpty() ? "OK Mapping2 " : "FEHLER Mapping2 ").append(datei).append(nl);
	                for (String d : d2) {
	                    out.append("  ").append(d).append(nl);
	                }
	            }
	        }
	        // Schritt 1 per Mapping (---MAPPING1 datei|DEFAULT) gegen den bisherigen Java-Code
	        if (conversionKeys.containsKey("MAPPING1")) {
	            org.mustangproject.intern.model.InternInvoice perMapping;
	            try {
	                perMapping = org.mustangproject.applus.APplusInterface.mappeAusgang1(content, conversionKeys);
	            } catch (Exception ex) {
	                out.append("FEHLER Mapping1 ").append(datei).append(": ").append(ex.getMessage()).append(nl);
	                continue;
	            }
	            java.util.List<String> d1 = org.mustangproject.intern.format.InternDiff.diff(direkt, perMapping);
	            String xmlMapping = erzeuge(perMapping, conversionKeys);
	            boolean gleich1 = d1.isEmpty() && xmlDirekt.equals(xmlMapping);
	            out.append(gleich1 ? "OK Mapping1 " : "FEHLER Mapping1 ").append(datei).append(nl);
	            for (String d : d1) {
	                out.append("  ").append(d).append(nl);
	            }
	            if (!xmlDirekt.equals(xmlMapping)) {
	                out.append("  E-Rechnung-XML weicht ab (Mapping1)").append(nl);
	            }
	        }
	    }
	    return out.toString();
	}

	/** Erzeugt die E-Rechnung; ein Abbruch wird als Text "ABBRUCH: ..." geliefert (gleicher Abbruch = gleiches Ergebnis). */
	/**
	 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Selbstpruefung Eingang Schritt 1.
	 * Je --input-file (XML oder PDF mit E-Rechnung): Mustang-Import + Java-Umsetzung gegen das Mapping
	 * (---EMAPPING1 datei|DEFAULT, ohne Angabe DEFAULT). Verglichen werden das Objekt und das einfache XML.
	 */
	public static String handlePruefeEingang(String[] args) throws Exception {
	    Map<String, String> keys = conversionKeys(args);
	    if (!keys.containsKey("EMAPPING1")) {
	        keys.put("EMAPPING1", "DEFAULT");
	    }
	    StringBuilder out = new StringBuilder();
	    final String nl = System.lineSeparator();
	    for (int i = 0; i < args.length - 1; i++) {
	        if (!args[i].equalsIgnoreCase("--input-file")) {
	            continue;
	        }
	        String datei = args[i + 1];
	        org.mustangproject.intern.model.InternInvoice ref = null;
	        String xml = null;
	        String javaFehler = null;
	        try {
	            org.mustangproject.ZUGFeRD.ZUGFeRDInvoiceImporter zii = new org.mustangproject.ZUGFeRD.ZUGFeRDInvoiceImporter();
	            zii.doIgnoreCalculationErrors();
	            zii.setPDFFilename(new File(datei).getAbsolutePath());
	            xml = zii.getMeta();
	            org.mustangproject.intern.conversion.InboundInvoiceProcessor p =
	                    org.mustangproject.intern.conversion.InboundInvoiceProcessor.createProcessor(zii.extractInvoice(), null);
	            p.process();
	            ref = p.getInternInvoice();
	        } catch (Throwable ex) {
	            javaFehler = String.valueOf(ex);
	        }
	        org.mustangproject.intern.model.InternInvoice mapping = null;
	        String mapFehler = null;
	        try {
	            if (xml == null) {
	                throw new Exception("keine E-Rechnungsdaten");
	            }
	            mapping = APplusInterface.mappeEingang1(xml, keys);
	        } catch (Throwable ex) {
	            mapFehler = String.valueOf(ex);
	        }
	        if (javaFehler != null || mapFehler != null) {
	            boolean beide = javaFehler != null && mapFehler != null;
	            out.append(beide ? "OK Eingang Abbruch beidseitig " : "FEHLER Eingang ").append(datei).append(nl);
	            out.append("  Java: ").append(javaFehler == null ? "erzeugt" : javaFehler)
	               .append(" / Mapping: ").append(mapFehler == null ? "erzeugt" : mapFehler).append(nl);
	            continue;
	        }
	        java.util.List<String> d = org.mustangproject.intern.format.InternDiff.diff(ref, mapping);
	        String xa = ref.export(org.mustangproject.intern.export.ExportFormat.XML);
	        String xb = mapping.export(org.mustangproject.intern.export.ExportFormat.XML);
	        boolean gleich = d.isEmpty() && xa.equals(xb);
	        out.append(gleich ? "OK Eingang " : "FEHLER Eingang ").append(datei)
	           .append(" (Positionen ").append(ref.getItems() == null ? 0 : ref.getItems().size()).append(")").append(nl);
	        for (String z : d) {
	            out.append("  ").append(z).append(nl);
	        }
	        if (d.isEmpty() && !xa.equals(xb)) {
	            out.append("  einfaches XML weicht ab").append(nl);
	        }
	    }
	    return out.toString();
	}

	private static String erzeuge(org.mustangproject.intern.model.InternInvoice inv, Map<String, String> keys) {
	    try {
	        org.mustangproject.intern.conversion.OutboundInvoiceProcessor p =
	                new org.mustangproject.intern.conversion.InternToMustangProcessor(inv, keys);
	        p.process();
	        return p.getInvoiceXML();
	    } catch (Throwable ex) {
	        Throwable t = ex;
	        while (t.getCause() != null) {
	            t = t.getCause();
	        }
	        return "ABBRUCH: " + t;
	    }
	}

	private static Map<String, String> conversionKeys(String[] args) {
	    Map<String, String> keys = new HashMap<String, String>();
	    for (int i = 0; i < args.length; i++) {
	        if (args[i].startsWith("---")) {
	            String key = args[i].substring(3).toUpperCase();
	            if (i + 1 < args.length && !args[i + 1].startsWith("---")) {
	                keys.put(key, args[i + 1]);
	                i++;
	            } else {
	                keys.put(key, "");
	            }
	        }
	    }
	    return keys;
	}

	/**
	 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Pflegeoberflaeche: Inhalt des mitgelieferten Standard-Mappings.
	 * {@code --stufe AUSGANG1|AUSGANG2|EINGANG1}
	 */
	public static String handleMappingStandard(String[] args) throws Exception {
	    return org.mustangproject.intern.format.MappingEngine.standardInhalt(
	            org.mustangproject.intern.format.MappingEngine.standardName(getArgValue(args, "--stufe")));
	}

	/**
	 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Pflegeoberflaeche: kompiliert ein Mapping (XSLT 3.0, Saxon).
	 * {@code --input-file <xslt>}. Ergebnis: leer = in Ordnung, sonst die Fehler (je Zeile einer).
	 */
	public static String handleMappingPruefen(String[] args) throws Exception {
	    String datei = getArgValue(args, "--input-file");
	    if (datei == null) {
	        throw new IllegalArgumentException("--input-file fehlt");
	    }
	    String fehler = org.mustangproject.intern.format.MappingEngine.pruefeKompilierung(datei);
	    return fehler == null ? "" : fehler;
	}

	/**
	 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Pflegeoberflaeche (Testlauf): fuehrt EINE Mapping-Stufe allein aus.
	 * {@code --stufe AUSGANG1|AUSGANG2|EINGANG1 --input-file <eingabe>} und die Konvertierungsschluessel;
	 * das Mapping waehlt der Schluessel der Stufe (MAPPING1/MAPPING2/EMAPPING1, fehlt = Standard).
	 * Eingabe EINGANG1: E-Rechnung (PDF oder XML), sonst XML. Ergebnis: Ausgabe des Mappings (Zwischenformat
	 * ueber InternXmlCodec normalisiert wie im Produktivweg), bei einem Fehler {@link #MAPPING_FEHLER} + Meldung.
	 */
	public static String handleMappingAnwenden(String[] args) throws Exception {
	    // Der Aufrufer (Wrapper) sieht stderr nicht: Fehler kommen als Ergebnis mit festem Praefix zurueck.
	    try {
	        return mappingAnwenden(args);
	    } catch (Throwable ex) {
	        String m = ex.getMessage();
	        return MAPPING_FEHLER + (m == null || m.isEmpty() ? ex.toString() : m);
	    }
	}

	private static String mappingAnwenden(String[] args) throws Exception {
	    String stufe = getArgValue(args, "--stufe");
	    String datei = getArgValue(args, "--input-file");
	    if (datei == null) {
	        throw new IllegalArgumentException("--input-file fehlt");
	    }
	    String name = org.mustangproject.intern.format.MappingEngine.standardName(stufe);
	    Map<String, String> keys = conversionKeys(args);
	    String eingabe;
	    if (name.equals(org.mustangproject.intern.format.MappingEngine.EINGANG_1)) {
	        org.mustangproject.ZUGFeRD.ZUGFeRDInvoiceImporter zii = new org.mustangproject.ZUGFeRD.ZUGFeRDInvoiceImporter();
	        zii.setPDFFilename(new File(datei).getAbsolutePath());
	        eingabe = zii.getMeta();
	        if (eingabe == null) {
	            throw new Exception("Keine E-Rechnungsdaten (CII/UBL) gefunden: " + datei);
	        }
	    } else {
	        eingabe = new String(java.nio.file.Files.readAllBytes(new File(datei).toPath()), java.nio.charset.StandardCharsets.UTF_8);
	    }
	    // Wie im Produktivweg: das Zwischenformat geht immer ueber InternXmlCodec (lesen + schreiben). Dabei
	    // kommen die Vorgabewerte dazu, und ein Ergebnis, das Java nicht lesen kann, faellt schon hier auf.
	    if (name.equals(org.mustangproject.intern.format.MappingEngine.AUSGANG_2)) {
	        eingabe = org.mustangproject.intern.format.InternXmlCodec.write(
	                org.mustangproject.intern.format.InternXmlCodec.read(eingabe));
	    }
	    String ergebnis = new org.mustangproject.intern.format.MappingEngine().transformiere(
	            keys.get(org.mustangproject.intern.format.MappingEngine.schluessel(stufe)), name, eingabe, keys);
	    if (!name.equals(org.mustangproject.intern.format.MappingEngine.AUSGANG_2)) {
	        ergebnis = org.mustangproject.intern.format.InternXmlCodec.write(
	                org.mustangproject.intern.format.InternXmlCodec.read(ergebnis));
	    }
	    return ergebnis;
	}

	public static String handleGenerateSimple(String[] args) throws Exception {
		String result = null;

		// Parse required arguments for XML generation
	    String inputFileContent = getArgValue(args, "--input-file");
	    if (inputFileContent == null) {
	        System.err.println("Error: --input-file parameter is required for 'GENERATE_SIMPLE'.");
	        System.exit(1);
	    }

		// Parse required arguments for XML generation
	    String outputFormat = getArgValue(args, "--output-format");
	    if (outputFormat == null) {
	        System.err.println("Error: --output-format parameter is required for 'GENERATE_SIMPLE'.");
	        System.exit(1);
	    }

	    String tempFilePath = null;
	    for (int i = 0; i < args.length - 1; i++) {
            if (args[i].equalsIgnoreCase("--temp-output-file")) {
            	tempFilePath = args[i + 1];
                break;
            }
        }

	    File inputFile = new File(inputFileContent);

	    result = APplusInterface.generateSimpleInvoice(inputFile, outputFormat, tempFilePath, conversionKeys(args));

	    return result;
	}

	/**
	 * CUSTOM:TEK/MEB:19.11.2026: Haengt eine ZUGFeRD-XML an eine bestehende PDF und hebt sie auf
	 * PDF/A-3 an - wie Mogler/src/AmcZugferdCombine.java, aber mit einstellbarem Producer/Creator
	 * (fuer die Cloud-Variante). Der Seiteninhalt wird nicht angefasst; die anschliessende
	 * Validierung gehoert dazu. Nicht eingebettete Standardschriften werden vorher eingebettet (PdfFontEmbedder).
	 *
	 * --input-pdf, --input-xml, --target-pdf, optional --producer, --creator.
	 * @return Profilname, das in die PDF geschrieben wurde
	 */
	public static String handleCombine(String[] args) throws Exception {
	    String pdf = getArgValue(args, "--input-pdf");
	    String xml = getArgValue(args, "--input-xml");
	    String target = getArgValue(args, "--target-pdf");
	    if (pdf == null || xml == null || target == null) {
	        System.err.println("Error: --input-pdf, --input-xml and --target-pdf are required for 'COMBINE'.");
	        System.exit(1);
	    }
	    String producer = getArgValue(args, "--producer");
	    String creator = getArgValue(args, "--creator");
	    byte[] xmlBytes = java.nio.file.Files.readAllBytes(new File(xml).toPath());
	    String profileName = combineProfile(new String(xmlBytes, java.nio.charset.StandardCharsets.UTF_8));
	    File out = new File(target);
	    if (out.exists() && !out.delete()) {
	        throw new IllegalStateException("Zieldatei laesst sich nicht ueberschreiben: " + target);
	    }
	    ZUGFeRDExporterFromA1 exporter = new ZUGFeRDExporterFromA1();
	    exporter.ignorePDFAErrors();
	    // CUSTOM:TEK/MEB:20.11.2026 (12a, A-12): nicht eingebettete Standardschriften vorher einbetten (PDF/A-3)
	    byte[] embedded = PdfFontEmbedder.embedStandardFonts(new File(pdf));
	    if (embedded != null) {
	        exporter.load(embedded);
	    } else {
	        exporter.load(new File(pdf).getAbsolutePath());
	    }
	    exporter.setProducer(producer == null ? "E-Rechnung" : producer)
	            .setCreator(creator == null ? "E-Rechnung" : creator)
	            .setZUGFeRDVersion(2)
	            .setProfile(Profiles.getByName(profileName, 2));
	    exporter.setXML(xmlBytes);
	    exporter.export(out.getAbsolutePath());
	    exporter.close();
	    return profileName;
	}

	/** Profil aus der Guideline-ID (ram:GuidelineSpecifiedDocumentContextParameter/ram:ID). */
	static String combineProfile(String xml) {
	    java.util.regex.Matcher m = java.util.regex.Pattern
	            .compile("GuidelineSpecifiedDocumentContextParameter>\\s*<[^>]*ID>([^<]+)<").matcher(xml);
	    if (!m.find()) {
	        return "EN16931";
	    }
	    String id = m.group(1).trim().toLowerCase();
	    if (id.contains("xrechnung")) {
	        return "XRECHNUNG";
	    }
	    if (id.contains("extended")) {
	        return "EXTENDED";
	    }
	    if (id.contains("basicwl")) {
	        return "BASICWL";
	    }
	    if (id.contains("minimum")) {
	        return "MINIMUM";
	    }
	    if (id.contains("basic")) {
	        return "BASIC";
	    }
	    return "EN16931";
	}

}
