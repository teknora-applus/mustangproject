<?xml version="1.0" encoding="UTF-8"?>
<!--
  E-Rechnung V3.0 - Ausgang Schritt 1: APplus-Rechnungsdaten (Span Anp_ERechnungSpan.xml) -> Zwischenformat V3
  This file is part of Featurepack E-Rechnung VT, Copyright by AM - Consulting GmbH 2025

  Ersetzt den festen Java-Code XMLInvoiceWorkerImpl (V2.x) 1:1. Jede Regel ist dort nachgebildet,
  auch die Eigenheiten (siehe Kommentare "wie V2"). Wer hier aendert, aendert die E-Rechnung.

  Eingabe:  <p2plus> mit den Span-Tags supplierAdresse, supplierFirma, supplierBank, customer*, personal*,
            zahlungsbed(lng), stdtxt(BP), ust, frachtkosten, rechnung, rechnungpos, rechnungpospos.
  Ausgabe:  <invoice version="3"> - Elementnamen = Feldnamen des Zwischenformats (siehe Doku Zwischenformat V3).
            Leeres Element = leerer Text, weggelassenes Element = kein Wert, nil="true" = Objekt ausdruecklich leer.
  Parameter: alle Konvertierungsschluessel der CLI (beim Aufruf Schluessel NAME = wert) kommen als xsl:param gleichen Namens an.

  Hilfsfunktion f:v($knoten, 'SPALTE') = erster Nachfahre mit diesem Namen, getrimmt; fehlt/leer -> kein Wert.
-->
<xsl:stylesheet version="3.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema"
    xmlns:f="urn:amc:erechnung:mapping"
    xmlns:map="http://www.w3.org/2005/xpath-functions/map"
    exclude-result-prefixes="xs f map">

  <xsl:output method="xml" indent="yes" encoding="UTF-8"/>

  <!-- Konvertierungsschluessel (CLI-Schluessel PERSONALDATA usw.) -->
  <xsl:param name="PERSONALDATA" as="xs:string" select="''"/>
  <xsl:param name="ZBDETAILS" as="xs:string" select="''"/>

  <!-- ================================================================ Hilfsfunktionen -->

  <!-- Wert einer Spalte: erster Nachfahre mit dem Namen, Leerraum aussen entfernt. Leeres Element -> kein Wert. -->
  <xsl:function name="f:v" as="xs:string?">
    <xsl:param name="e" as="element()?"/>
    <xsl:param name="name" as="xs:string"/>
    <xsl:variable name="n" select="($e//*[name() = $name])[1]"/>
    <xsl:sequence select="if (exists($n) and string($n) ne '') then replace(string($n), '^\s+|\s+$', '') else ()"/>
  </xsl:function>

  <!-- Wert vorhanden und nicht leer -->
  <xsl:function name="f:da" as="xs:boolean">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="exists($s) and $s ne ''"/>
  </xsl:function>

  <!-- APplus-Wahrheitswert: 1/true -> true, sonst false; kein Wert -> kein Wert -->
  <xsl:function name="f:bool" as="xs:string?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="if (empty($s)) then () else if ($s = '1' or lower-case($s) = 'true') then 'true' else 'false'"/>
  </xsl:function>

  <!-- Zahl wie Java BigDecimal: nur gueltige Zahlen, Text unveraendert (Nachkommastellen bleiben) -->
  <xsl:function name="f:zahl" as="xs:string?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:sequence select="if (f:da($s) and matches($s, '^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?$')) then $s else ()"/>
  </xsl:function>

  <!-- Datum streng yyyy-MM-dd (wie V2: '2026-11-30T00:00:00.000' ergibt hier KEIN Datum).
       Wie Java (ResolverStyle.SMART): Tag 29-31 ueber das Monatsende hinaus wird auf den letzten Tag gesetzt. -->
  <xsl:function name="f:datum" as="xs:string?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:choose>
      <xsl:when test="not(f:da($s)) or not(matches($s, '^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$'))"/>
      <xsl:when test="$s castable as xs:date"><xsl:sequence select="$s"/></xsl:when>
      <xsl:otherwise>
        <xsl:variable name="erster" select="xs:date(substring($s, 1, 8) || '01')"/>
        <xsl:variable name="letzter" select="$erster + xs:yearMonthDuration('P1M') - xs:dayTimeDuration('P1D')"/>
        <xsl:sequence select="string($letzter)"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- Datum aus Datum+Uhrzeit (yyyy-MM-ddTHH:mm...), Tagesanteil -->
  <xsl:function name="f:datumAusZeit" as="xs:string?">
    <xsl:param name="s" as="xs:string?"/>
    <xsl:param name="feld" as="xs:string"/>
    <xsl:choose>
      <xsl:when test="not(f:da($s))"/>
      <xsl:when test="matches($s, '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,9})?)?$') and substring($s, 1, 10) castable as xs:date">
        <xsl:sequence select="substring($s, 1, 10)"/>
      </xsl:when>
      <xsl:otherwise>
        <!-- wie V2: LocalDateTime.parse bricht ab -->
        <xsl:message terminate="yes" error-code="f:DATUM">Ungueltiges Datum in <xsl:value-of select="$feld"/>: '<xsl:value-of select="$s"/>'</xsl:message>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <!-- Erstes Element mit diesem Tag im Dokument -->
  <xsl:function name="f:tag" as="element()?">
    <xsl:param name="doc" as="node()"/>
    <xsl:param name="name" as="xs:string"/>
    <xsl:sequence select="($doc//*[name() = $name])[1]"/>
  </xsl:function>

  <!-- Element ausgeben, wenn ein Wert da ist -->
  <xsl:template name="feld">
    <xsl:param name="name" as="xs:string"/>
    <xsl:param name="wert" as="xs:string?"/>
    <xsl:if test="exists($wert)">
      <xsl:element name="{$name}"><xsl:value-of select="$wert"/></xsl:element>
    </xsl:if>
  </xsl:template>

  <!-- ================================================================ Wurzel -->

  <xsl:variable name="doc" select="/"/>
  <xsl:variable name="rechnung" select="f:tag(/, 'rechnung')"/>
  <xsl:variable name="zolltarifDrucken" select="f:bool(f:v($rechnung, 'PRINTCUSTOMSNUMBER')) = 'true'"/>

  <xsl:template match="/">
    <invoice version="3">
      <xsl:call-template name="verkaeufer"/>
      <xsl:call-template name="kunde"/>
      <xsl:call-template name="lieferadresse"/>
      <xsl:call-template name="manuelleLieferadresse"/>
      <xsl:call-template name="rechnungsadresse"/>
      <xsl:call-template name="bearbeiter"/>
      <xsl:call-template name="metadaten"/>
      <xsl:call-template name="betraege"/>
      <xsl:call-template name="zahlungsbedingung"/>
      <xsl:call-template name="steuer"/>
      <xsl:call-template name="frachtkosten"/>
      <xsl:call-template name="texte"/>
      <xsl:call-template name="erechnungsdaten"/>
      <xsl:call-template name="positionen"/>
    </invoice>
  </xsl:template>

  <!-- ================================================================ Adressen -->

  <!-- Gemeinsame Adressfelder aus ADRESSE/FIRMA/BANK. $dunsMitFirma: DUNS-Rueckfall auf FIRMA (alle ausser Rechnungsadresse) -->
  <xsl:template name="adressfelder">
    <xsl:param name="adr" as="element()?"/>
    <xsl:param name="firma" as="element()?"/>
    <xsl:param name="bank" as="element()?"/>
    <xsl:param name="dunsMitFirma" as="xs:boolean" select="true()"/>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'partyId'"/><xsl:with-param name="wert" select="f:v($adr, 'ANP_PARTYID')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'glnId'"/><xsl:with-param name="wert" select="f:v($adr, 'ANP_GLN')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'duns'"/><xsl:with-param name="wert"
        select="if (f:da(f:v($adr, 'DUNSNR')) or not($dunsMitFirma)) then f:v($adr, 'DUNSNR') else f:v($firma, 'DUNSNR')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName1'"/><xsl:with-param name="wert" select="f:v($adr, 'FIRMA1')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName2'"/><xsl:with-param name="wert" select="f:v($adr, 'FIRMA2')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName3'"/><xsl:with-param name="wert" select="f:v($adr, 'FIRMA3')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'countryIso'"/><xsl:with-param name="wert" select="f:v($adr, 'LANDISO')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'name'"/><xsl:with-param name="wert" select="f:v($adr, 'NAME')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'department'"/><xsl:with-param name="wert" select="f:v($adr, 'ABTEILUNG')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'city'"/><xsl:with-param name="wert" select="f:v($adr, 'ORT')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'postalCode'"/><xsl:with-param name="wert" select="f:v($adr, 'PLZ')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'postalCode2'"/><xsl:with-param name="wert" select="f:v($adr, 'PLZ2')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'street'"/><xsl:with-param name="wert" select="f:v($adr, 'STRASSE')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'fax'"/><xsl:with-param name="wert" select="f:v($adr, 'TELEFAX')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'phone'"/><xsl:with-param name="wert" select="f:v($adr, 'TELEFON')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'email'"/><xsl:with-param name="wert" select="f:v($adr, 'EMAIL')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'dunsNumber'"/><xsl:with-param name="wert" select="f:v($adr, 'DUNSNR')"/></xsl:call-template>
    <!-- USt-IdNr.: Adresse, sonst Firma -->
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'vatId'"/><xsl:with-param name="wert"
        select="if (f:da(f:v($adr, 'EGSTEUERNR'))) then f:v($adr, 'EGSTEUERNR') else f:v($firma, 'EGSTEUERNR')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'commercialRegister'"/><xsl:with-param name="wert" select="f:v($firma, 'HANDELSREGISTER')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'managingDirector1'"/><xsl:with-param name="wert" select="f:v($firma, 'GF1')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'managingDirector2'"/><xsl:with-param name="wert" select="f:v($firma, 'GF2')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxNumber'"/><xsl:with-param name="wert" select="f:v($firma, 'STEUERNUMMER')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'bic'"/><xsl:with-param name="wert" select="f:v($bank, 'SWIFT')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'iban'"/><xsl:with-param name="wert" select="f:v($firma, 'IBAN')"/></xsl:call-template>
    <xsl:call-template name="feld"><xsl:with-param name="name" select="'paymentMethods'"/><xsl:with-param name="wert" select="f:v($firma, 'ZAHLARTEN')"/></xsl:call-template>
  </xsl:template>

  <!-- Factoring (stdtxtBP mit ANP_BRIEFPAPIER = 1) -->
  <xsl:variable name="bp" select="f:tag(/, 'stdtxtBP')"/>
  <xsl:variable name="factoring" select="exists($bp) and f:v($bp, 'ANP_BRIEFPAPIER') = '1'"/>

  <xsl:template name="verkaeufer">
    <xsl:variable name="adr" select="f:tag($doc, 'supplierAdresse')"/>
    <xsl:variable name="firma" select="f:tag($doc, 'supplierFirma')"/>
    <xsl:variable name="bank" select="f:tag($doc, 'supplierBank')"/>
    <xsl:variable name="felder">
      <xsl:call-template name="adressfelder">
        <xsl:with-param name="adr" select="$adr"/>
        <xsl:with-param name="firma" select="$firma"/>
        <xsl:with-param name="bank" select="$bank"/>
      </xsl:call-template>
    </xsl:variable>
    <xsl:variable name="bpIban" select="if ($factoring) then f:v($bp, 'ANP_IBAN') else ()"/>
    <sellerAddress>
      <!-- Factoring ueberschreibt IBAN (ohne Leerzeichen), BIC, USt-IdNr., Steuernummer -->
      <xsl:variable name="ersatz" as="map(xs:string, xs:string?)" select="map{
          'iban': if (exists($bpIban)) then replace($bpIban, '\s+', '') else (),
          'bic': if ($factoring) then f:v($bp, 'ANP_BANKBIC') else (),
          'vatId': if ($factoring) then f:v($bp, 'ANP_USTID') else (),
          'taxNumber': if ($factoring) then f:v($bp, 'ANP_STEUERNUMMER') else () }"/>
      <xsl:for-each select="$felder/*">
        <xsl:choose>
          <xsl:when test="exists($ersatz(name()))"/>
          <xsl:otherwise><xsl:copy-of select="."/></xsl:otherwise>
        </xsl:choose>
      </xsl:for-each>
      <xsl:for-each select="map:keys($ersatz)">
        <xsl:sort select="."/>
        <xsl:if test="exists($ersatz(.))">
          <xsl:element name="{.}"><xsl:value-of select="$ersatz(.)"/></xsl:element>
        </xsl:if>
      </xsl:for-each>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'accountName'"/><xsl:with-param name="wert" select="if ($factoring) then f:v($bp, 'ANP_KONTOINHABER') else ()"/></xsl:call-template>
      <!-- weitere Bankverbindungen (FIRMA.ANP_IBAN2/3, BIC ANP_SWIFT2/3); bei Factoring mit IBAN entfallen sie -->
      <xsl:if test="empty($bpIban)">
        <xsl:variable name="konten" as="element()*">
          <xsl:for-each select="2, 3">
            <xsl:variable name="iban" select="replace(string(f:v($firma, 'ANP_IBAN' || .)), ' ', '')"/>
            <xsl:variable name="bic" select="f:v($firma, 'ANP_SWIFT' || .)"/>
            <xsl:if test="$iban ne ''">
              <item>
                <value><xsl:value-of select="$iban"/></value>
                <xsl:choose>
                  <xsl:when test="f:da($bic)"><value><xsl:value-of select="$bic"/></value></xsl:when>
                  <xsl:otherwise><value nil="true"/></xsl:otherwise>
                </xsl:choose>
              </item>
            </xsl:if>
          </xsl:for-each>
        </xsl:variable>
        <xsl:if test="exists($konten)"><additionalBankAccounts><xsl:copy-of select="$konten"/></additionalBankAccounts></xsl:if>
      </xsl:if>
    </sellerAddress>
  </xsl:template>

  <xsl:template name="kunde">
    <customerAddress>
      <xsl:call-template name="adressfelder">
        <xsl:with-param name="adr" select="f:tag($doc, 'customerAdresse')"/>
        <xsl:with-param name="firma" select="f:tag($doc, 'customerFirma')"/>
        <xsl:with-param name="bank" select="f:tag($doc, 'customerBank')"/>
      </xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'mandateReference'"/><xsl:with-param name="wert" select="f:v(f:tag($doc, 'customerFirma'), 'ANP_MANDATSREFERENZ')"/></xsl:call-template>
    </customerAddress>
  </xsl:template>

  <!-- Kundenadresse als Rueckfall (Felder wie V2 kopiert) -->
  <xsl:template name="kundeAlsRueckfall">
    <xsl:param name="mitMandat" as="xs:boolean"/>
    <xsl:call-template name="adressfelder">
      <xsl:with-param name="adr" select="f:tag($doc, 'customerAdresse')"/>
      <xsl:with-param name="firma" select="f:tag($doc, 'customerFirma')"/>
      <xsl:with-param name="bank" select="f:tag($doc, 'customerBank')"/>
    </xsl:call-template>
    <xsl:if test="$mitMandat">
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'mandateReference'"/><xsl:with-param name="wert" select="f:v(f:tag($doc, 'customerFirma'), 'ANP_MANDATSREFERENZ')"/></xsl:call-template>
    </xsl:if>
  </xsl:template>

  <xsl:template name="lieferadresse">
    <xsl:variable name="adr" select="f:tag($doc, 'customerLAdresse')"/>
    <deliveryAddress>
      <xsl:choose>
        <xsl:when test="exists($adr/descendant::*)">
          <xsl:call-template name="adressfelder">
            <xsl:with-param name="adr" select="$adr"/>
            <xsl:with-param name="firma" select="f:tag($doc, 'customerLFirma')"/>
            <xsl:with-param name="bank" select="f:tag($doc, 'customerLBank')"/>
          </xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="kundeAlsRueckfall"><xsl:with-param name="mitMandat" select="false()"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </deliveryAddress>
  </xsl:template>

  <!-- Manuelle Lieferadresse aus dem Rechnungskopf (L*-Felder), nur bei LADRMANUELL -->
  <xsl:template name="manuelleLieferadresse">
    <xsl:variable name="ladr" select="f:tag($doc, 'customerLAdresse')"/>
    <xsl:variable name="lfirma" select="f:tag($doc, 'customerLFirma')"/>
    <xsl:variable name="manuell" select="f:v($rechnung, 'LADRMANUELL')"/>
    <xsl:choose>
      <xsl:when test="empty($manuell) or $manuell = ('0', '')">
        <manualDeliveryAddress nil="true"/>
      </xsl:when>
      <xsl:otherwise>
        <manualDeliveryAddress>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName1'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LFIRMA')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName2'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LFIRMA2')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'companyName3'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LFIRMA3')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'countryIso'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LANDISO')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'name'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LNAME')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'department'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LABTEILUNG')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'city'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LORT')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'postalCode'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LPLZ')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'postalCode2'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LPLZ2')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'street'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LSTRASSE')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'fax'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LTELEFAX')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'phone'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LTELEFON')"/></xsl:call-template>
          <!-- E-Mail: aus der Lieferadresse, sonst vom Kunden -->
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'email'"/><xsl:with-param name="wert"
              select="if (exists($ladr/descendant::*)) then f:v($ladr, 'EMAIL') else f:v(f:tag($doc, 'customerAdresse'), 'EMAIL')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'dunsNumber'"/><xsl:with-param name="wert" select="f:v($lfirma, 'DUNSNR')"/></xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'vatId'"/><xsl:with-param name="wert"
              select="if (f:da(f:v($rechnung, 'LEGSTEUERNR'))) then f:v($rechnung, 'LEGSTEUERNR') else f:v($lfirma, 'EGSTEUERNR')"/></xsl:call-template>
        </manualDeliveryAddress>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <xsl:template name="rechnungsadresse">
    <xsl:variable name="adr" select="f:tag($doc, 'customerRAdresse')"/>
    <xsl:variable name="firma" select="f:tag($doc, 'customerRFirma')"/>
    <invoiceAddress>
      <xsl:choose>
        <xsl:when test="exists($adr/descendant::*)">
          <!-- wie V2: DUNS hier ohne Rueckfall auf FIRMA -->
          <xsl:call-template name="adressfelder">
            <xsl:with-param name="adr" select="$adr"/>
            <xsl:with-param name="firma" select="$firma"/>
            <xsl:with-param name="bank" select="f:tag($doc, 'customerRBank')"/>
            <xsl:with-param name="dunsMitFirma" select="false()"/>
          </xsl:call-template>
          <xsl:call-template name="feld"><xsl:with-param name="name" select="'mandateReference'"/><xsl:with-param name="wert" select="f:v($firma, 'ANP_MANDATSREFERENZ')"/></xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="kundeAlsRueckfall"><xsl:with-param name="mitMandat" select="true()"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </invoiceAddress>
  </xsl:template>

  <!-- Bearbeiter: Kontaktdaten aus PERSONAL (Schluessel PERSONALDATA = PERSONAL) oder aus seiner ADRESSE -->
  <xsl:template name="bearbeiter">
    <xsl:variable name="p" select="f:tag($doc, 'personal')"/>
    <xsl:variable name="pa" select="f:tag($doc, 'personalAdresse')"/>
    <xsl:variable name="ausPersonal" select="lower-case($PERSONALDATA) = 'personal'"/>
    <processor>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'name'"/><xsl:with-param name="wert" select="f:v($p, 'NAME')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'email'"/><xsl:with-param name="wert" select="if ($ausPersonal) then f:v($p, 'ANP_EMAIL') else f:v($pa, 'EMAIL')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'phone'"/><xsl:with-param name="wert" select="if ($ausPersonal) then f:v($p, 'ANP_TELDURCHWAHL') else f:v($pa, 'TELEFON')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'fax'"/><xsl:with-param name="wert" select="if ($ausPersonal) then f:v($p, 'ANP_FAXDURCHWAHL') else f:v($pa, 'TELEFAX')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'department'"/><xsl:with-param name="wert" select="if ($ausPersonal) then f:v($p, 'ABTEILUNG') else f:v($pa, 'ABTEILUNG')"/></xsl:call-template>
    </processor>
  </xsl:template>

  <!-- ================================================================ Kopf -->

  <xsl:template name="metadaten">
    <metadata>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'invoiceNumber'"/><xsl:with-param name="wert" select="f:v($rechnung, 'RECHNUNG')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'invoiceType'"/><xsl:with-param name="wert" select="f:v($rechnung, 'ART')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'invoiceTypePa'"/><xsl:with-param name="wert" select="f:v($rechnung, 'PARECHNUNGSART')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'currency'"/><xsl:with-param name="wert" select="f:v($rechnung, 'WAEHRUNG')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'customerOrderNumber'"/><xsl:with-param name="wert" select="f:v($rechnung, 'IHREBESTELLUNG')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'orderDate'"/><xsl:with-param name="wert" select="f:datumAusZeit(f:v($rechnung, 'BESTELLDATUM'), 'BESTELLDATUM')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'originalInvoice'"/><xsl:with-param name="wert" select="f:v($rechnung, 'URRECHNUNG')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'orderNumber'"/><xsl:with-param name="wert" select="f:v($rechnung, 'AUFTRAG')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'language'"/><xsl:with-param name="wert" select="f:v($rechnung, 'SPRACHE')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'deliveryDate'"/><xsl:with-param name="wert" select="f:datumAusZeit(f:v($rechnung, 'ANP_LIEFERTERMIN'), 'ANP_LIEFERTERMIN')"/></xsl:call-template>
      <!-- Rechnungs- und Leistungsdatum gehen als Text weiter (Verarbeitung in Schritt 2) -->
      <xsl:variable name="re" select="f:v($rechnung, 'DATUM')"/>
      <xsl:variable name="ld" select="f:v($rechnung, 'LEISTUNGSDATUM')"/>
      <xsl:if test="f:da($re) or f:da($ld)">
        <additionalData>
          <xsl:if test="f:da($re)"><entry key="INVOICE_DATE"><xsl:value-of select="$re"/></entry></xsl:if>
          <xsl:if test="f:da($ld)"><entry key="SERVICE_DATE"><xsl:value-of select="$ld"/></entry></xsl:if>
        </additionalData>
      </xsl:if>
    </metadata>
  </xsl:template>

  <xsl:template name="betraege">
    <amounts>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'discountAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($rechnung, 'RABATTPREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'netAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($rechnung, 'NETTOERLOES'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($rechnung, 'USTPREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'grossAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($rechnung, 'BRUTTO'))"/></xsl:call-template>
    </amounts>
  </xsl:template>

  <!-- Zahlungsbedingung: Text der Sprache vor Stammtext; Schluessel ZBDETAILS (XML) liefert Zusatzwerte -->
  <xsl:template name="zahlungsbedingung">
    <xsl:variable name="lng" select="f:v(f:tag($doc, 'zahlungsbedlng'), 'HTMLZBTXT')"/>
    <xsl:variable name="text" select="if (f:da($lng)) then $lng else f:v(f:tag($doc, 'zahlungsbed'), 'HTMLZBTXT')"/>
    <paymentTerms>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'paymentTermsText'"/><xsl:with-param name="wert" select="$text"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'valueDate'"/><xsl:with-param name="wert" select="f:datum(f:v($rechnung, 'VALUTADATUM'))"/></xsl:call-template>
      <xsl:if test="normalize-space($ZBDETAILS) ne ''">
        <xsl:variable name="zb" select="parse-xml($ZBDETAILS)/*"/>
        <xsl:if test="exists($zb/*)">
          <additionalData>
            <!-- bei doppeltem Namen gilt der letzte (wie V2) -->
            <xsl:for-each-group select="$zb/*" group-by="upper-case(name())">
              <entry key="{current-grouping-key()}"><xsl:value-of select="replace(string(current-group()[last()]), '^\s+|\s+$', '')"/></entry>
            </xsl:for-each-group>
          </additionalData>
        </xsl:if>
      </xsl:if>
    </paymentTerms>
  </xsl:template>

  <xsl:template name="steuer">
    <xsl:variable name="u" select="f:tag($doc, 'ust')"/>
    <tax>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxCategory'"/><xsl:with-param name="wert" select="f:v($u, 'KATEGORIE')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($u, 'BETRAG'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxRate'"/><xsl:with-param name="wert" select="f:zahl(f:v($u, 'UST'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxBase'"/><xsl:with-param name="wert" select="f:zahl(f:v($u, 'ERLOES'))"/></xsl:call-template>
    </tax>
  </xsl:template>

  <xsl:template name="frachtkosten">
    <xsl:variable name="fk" select="f:tag($doc, 'frachtkosten')"/>
    <shippingCosts>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'amount'"/><xsl:with-param name="wert" select="f:zahl(f:v($fk, 'FRACHTKOSTENBETRAG'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxCategory'"/><xsl:with-param name="wert" select="f:v($fk, 'FRACHTKOSTENUSTKATEGORIE')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxRate'"/><xsl:with-param name="wert" select="f:zahl(f:v($fk, 'FRACHTKOSTENUSTPROZENT'))"/></xsl:call-template>
    </shippingCosts>
  </xsl:template>

  <xsl:template name="texte">
    <texts>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'standardText'"/><xsl:with-param name="wert" select="f:v(f:tag($doc, 'stdtxt'), 'HTMLSTDTXT')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'freeText'"/><xsl:with-param name="wert" select="f:v($rechnung, 'HTMLFREITEXT')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'customerText'"/><xsl:with-param name="wert" select="f:v($rechnung, 'HTMLIHRTEXT')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'footerText'"/><xsl:with-param name="wert" select="f:v($rechnung, 'HTMLFUSSTEXT')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'headerText'"/><xsl:with-param name="wert" select="f:v($rechnung, 'HTMLKOPFTEXT')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'factoringText'"/><xsl:with-param name="wert" select="if ($factoring) then f:v($bp, 'HTMLSTDTXT') else ()"/></xsl:call-template>
      <!-- "Ihre Zeichen" fuer BT-19 (Schluessel ACCOUNTINGREF) -->
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'customerReference'"/><xsl:with-param name="wert" select="f:v($rechnung, 'IHRTEXT')"/></xsl:call-template>
    </texts>
  </xsl:template>

  <xsl:template name="erechnungsdaten">
    <eInvoiceData>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'routeId'"/><xsl:with-param name="wert" select="f:v($rechnung, 'LEITWEGID')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'dispatchMethod'"/><xsl:with-param name="wert" select="f:v($rechnung, 'EINVOICE_DISPATCH')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'interfaceType'"/><xsl:with-param name="wert" select="f:v($rechnung, 'EINVOICE_INTERFACE')"/></xsl:call-template>
    </eInvoiceData>
  </xsl:template>

  <!-- ================================================================ Positionen -->

  <xsl:template name="betragsfelder">
    <xsl:param name="p" as="element()"/>
    <amounts>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'revenue'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'ERLOES'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'netRevenue'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'NETTOERLOES'))"/></xsl:call-template>
      <!-- wie V2: "gross" ist der Listenpreis PREIS -->
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'gross'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'PREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'net'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'NETTO'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'netApplication'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'NETTOANTRAG'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'packageQuantity'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'PACKMENGE'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'pricePerUnit'"/><xsl:with-param name="wert" select="f:v($p, 'PREISME')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'price'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'PREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'quantityDiscount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'MRABATT'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'quantityDiscountAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'MRABATTPREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'discount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'RABATT'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'discount2'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'RABATT2'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'discountAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'RABATTPREIS'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'discountAmount2'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'RABATTPREIS2'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'unitRevenue'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'STKERLOES'))"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'mengeInPreisMe'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'ANP_MENGEINPREISME'))"/></xsl:call-template>
      <tax>
        <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'USTPREIS'))"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxCategory'"/><xsl:with-param name="wert" select="f:v($p, 'USTKATEGORIE')"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxRate'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'UST'))"/></xsl:call-template>
        <xsl:call-template name="feld"><xsl:with-param name="name" select="'taxText'"/><xsl:with-param name="wert" select="f:v($p, 'ANP_USTTEXT')"/></xsl:call-template>
      </tax>
    </amounts>
  </xsl:template>

  <xsl:template name="stammdaten">
    <xsl:param name="p" as="element()"/>
    <masterData>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'batch'"/><xsl:with-param name="wert" select="f:v($p, 'CHARGE')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'countryOfOrigin'"/><xsl:with-param name="wert" select="f:v($p, 'URSPRUNGSLANDISO')"/></xsl:call-template>
      <!-- Zolltarifnummer nur mit Kopf-Kenner "Zolltarifnr. drucken" -->
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'customsTariffNumber'"/><xsl:with-param name="wert" select="if ($zolltarifDrucken) then f:v($p, 'ZOLLTARIFNR') else ()"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'eanCode'"/><xsl:with-param name="wert" select="f:v($p, 'EANCODE')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'articleNumber'"/><xsl:with-param name="wert" select="f:v($p, 'ARTIKEL')"/></xsl:call-template>
      <xsl:call-template name="feld"><xsl:with-param name="name" select="'customerArticleNumber'"/><xsl:with-param name="wert" select="f:v($p, 'KARTIKEL')"/></xsl:call-template>
    </masterData>
  </xsl:template>

  <xsl:template name="positionen">
    <xsl:variable name="unter" select="$doc//*[name() = 'rechnungpospos'][string(@anp_db_pos) ne '']"/>
    <xsl:variable name="pos" select="$doc//*[name() = 'rechnungpos']"/>
    <xsl:if test="exists($pos)">
      <items>
        <xsl:for-each select="$pos">
          <xsl:variable name="p" select="."/>
          <item>
            <xsl:call-template name="betragsfelder"><xsl:with-param name="p" select="$p"/></xsl:call-template>
            <xsl:call-template name="stammdaten"><xsl:with-param name="p" select="$p"/></xsl:call-template>
            <text>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'quantityText'"/><xsl:with-param name="wert" select="f:v($p, 'HTMLANZTEXT')"/></xsl:call-template>
              <!-- Bezeichnung: NAME, sonst NAMEINTERN -->
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'name'"/><xsl:with-param name="wert" select="if (f:da(f:v($p, 'NAME'))) then f:v($p, 'NAME') else f:v($p, 'NAMEINTERN')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'text'"/><xsl:with-param name="wert" select="f:v($p, 'HTMLTEXT')"/></xsl:call-template>
            </text>
            <references>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'originalInvoice'"/><xsl:with-param name="wert" select="f:v($p, 'URRECHNUNG')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'originalInvoicePosition'"/><xsl:with-param name="wert" select="if (f:da(f:v($p, 'URRECHPOS'))) then f:v($p, 'URRECHPOS') else f:v($p, 'URRECHNUNGPOS')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'order'"/><xsl:with-param name="wert" select="f:v($p, 'AUFTRAG')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'orderPosition'"/><xsl:with-param name="wert" select="f:v($p, 'AUFTRAGPOS')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'deliveryNote'"/><xsl:with-param name="wert" select="f:v($p, 'LIEFERSCHEIN')"/></xsl:call-template>
              <xsl:variable name="urDatum" select="f:v($p, 'ANP_URRECHNUNGDATUM')"/>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'originalInvoiceDate'"/><xsl:with-param name="wert"
                  select="if (string-length($urDatum) ge 10) then f:datum(substring($urDatum, 1, 10)) else ()"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'originalInvoiceTypePa'"/><xsl:with-param name="wert" select="f:v($p, 'ANP_URPARECHNUNGSART')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'positionType'"/><xsl:with-param name="wert" select="f:v($p, 'ART')"/></xsl:call-template>
              <!-- Span ab V2.8 liefert die Spalte immer (auch leer) -->
              <originalInvoiceTypePaKnown><xsl:value-of select="exists($p//*[name() = 'ANP_URPARECHNUNGSART'])"/></originalInvoiceTypePaKnown>
            </references>
            <specialFlags>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'textPosition'"/><xsl:with-param name="wert" select="f:v($p, 'TEXTPOS')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'chapterSum'"/><xsl:with-param name="wert" select="f:v($p, 'KAPITELSUMME')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'subtotal'"/><xsl:with-param name="wert" select="f:v($p, 'ZWISCHENSUMME')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'subtotalTo'"/><xsl:with-param name="wert" select="f:v($p, 'ZSBIS')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'subtotalFrom'"/><xsl:with-param name="wert" select="f:v($p, 'ZSVON')"/></xsl:call-template>
              <xsl:call-template name="feld"><xsl:with-param name="name" select="'package_'"/><xsl:with-param name="wert" select="f:v($p, 'PAKET')"/></xsl:call-template>
              <!-- Paketpreis: POSITION = SETNR -->
              <isPackagePrice><xsl:value-of select="exists(f:v($p, 'POSITION')) and exists(f:v($p, 'SETNR')) and f:v($p, 'POSITION') = f:v($p, 'SETNR')"/></isPackagePrice>
            </specialFlags>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'date'"/><xsl:with-param name="wert" select="f:datum(f:v($p, 'DATUM'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'dontPrint'"/><xsl:with-param name="wert" select="f:bool(f:v($p, 'DONTPRINT'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'dontPrintPrice'"/><xsl:with-param name="wert" select="f:bool(f:v($p, 'DONTPRINTPRICE'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'printPosition'"/><xsl:with-param name="wert" select="f:bool(f:v($p, 'POSDRUCKEN'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'inventory'"/><xsl:with-param name="wert" select="f:v($p, 'INVENTAR')"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'isBom'"/><xsl:with-param name="wert" select="f:bool(f:v($p, 'ISSTUELI'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'serviceDate'"/><xsl:with-param name="wert" select="f:datum(f:v($p, 'LEISTUNGSDATUM'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'quantity'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'MENGE'))"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'position'"/><xsl:with-param name="wert" select="f:v($p, 'POSITION')"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'userPos'"/><xsl:with-param name="wert" select="f:v($p, 'USERPOS')"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'unit'"/><xsl:with-param name="wert" select="f:v($p, 'VKME')"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'materialCostType'"/><xsl:with-param name="wert" select="f:v($p, 'MTZART')"/></xsl:call-template>
            <xsl:call-template name="feld"><xsl:with-param name="name" select="'materialCostAmount'"/><xsl:with-param name="wert" select="f:zahl(f:v($p, 'MTZSUM'))"/></xsl:call-template>
            <!-- Unterpositionen ueber das Attribut anp_db_pos -->
            <xsl:variable name="dbPos" select="string($p/@anp_db_pos)"/>
            <xsl:variable name="meine" select="if ($dbPos ne '') then $unter[string(@anp_db_pos) = $dbPos] else ()"/>
            <subItems>
              <xsl:for-each select="$meine">
                <xsl:variable name="u" select="."/>
                <item>
                  <xsl:call-template name="betragsfelder"><xsl:with-param name="p" select="$u"/></xsl:call-template>
                  <xsl:call-template name="stammdaten"><xsl:with-param name="p" select="$u"/></xsl:call-template>
                  <text>
                    <xsl:call-template name="feld"><xsl:with-param name="name" select="'name'"/><xsl:with-param name="wert" select="f:v($u, 'NAME')"/></xsl:call-template>
                    <!-- wie V2: Spalte HTML (der Span liefert HTMLTEXT - Text der Unterposition bleibt deshalb leer) -->
                    <xsl:call-template name="feld"><xsl:with-param name="name" select="'text'"/><xsl:with-param name="wert" select="f:v($u, 'HTML')"/></xsl:call-template>
                  </text>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'date'"/><xsl:with-param name="wert" select="f:datum(f:v($u, 'DATUM'))"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'dontCalculate'"/><xsl:with-param name="wert" select="f:v($u, 'DONTCALC')"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'dontPrint'"/><xsl:with-param name="wert" select="f:v($u, 'DONTPRINT')"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'dontPrintPrice'"/><xsl:with-param name="wert" select="f:v($u, 'DONTPRINTPRICE')"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'quantity'"/><xsl:with-param name="wert" select="f:zahl(f:v($u, 'MENGE'))"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'position'"/><xsl:with-param name="wert" select="f:v($u, 'POSITION')"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'subPosition'"/><xsl:with-param name="wert" select="f:v($u, 'SUBPOS')"/></xsl:call-template>
                  <xsl:call-template name="feld"><xsl:with-param name="name" select="'unit'"/><xsl:with-param name="wert" select="f:v($u, 'VKME')"/></xsl:call-template>
                </item>
              </xsl:for-each>
            </subItems>
          </item>
        </xsl:for-each>
      </items>
    </xsl:if>
  </xsl:template>

</xsl:stylesheet>
