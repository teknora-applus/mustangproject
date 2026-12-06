/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.model;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Rechnungsposition
 */
public class InternInvoiceItem {
    // CUSTOM:TEK/MEB:19.11.2026: optionaler Erweiterungsabschnitt der Cloud-Variante
    // (<zusatz> bzw. <zusatz>/<zeile pos="n">). Fehlt er, aendert sich nichts.
    // CUSTOM:TEK/MEB:06.12.2026: transient - gehoert nicht ins Zwischenformat (InternXmlCodec/InternDiff
    // ueberspringen transiente Felder); ohne das brach der Codec bei gesetztem <zusatz> und die Selbstpruefung ab.
    private transient org.w3c.dom.Element extension;

    @com.fasterxml.jackson.annotation.JsonIgnore
    public org.w3c.dom.Element getExtension() {
        return extension;
    }

    public void setExtension(org.w3c.dom.Element extension) {
        this.extension = extension;
    }

    private InternItemAmounts amounts;
    private InternItemMasterData masterData;
    private InternItemText text;
    private InternItemReferences references;
    private InternItemSpecialFlags specialFlags;
    private LocalDate date;
    private Boolean dontPrint;
    private Boolean dontPrintPrice;
    private Boolean printPosition;
    private String inventory;
    private Boolean isBom;
    private LocalDate serviceDate;
    private BigDecimal quantity;
    private String position;
    private String userPos;
    private String unit;
    private String materialCostType;
    private BigDecimal materialCostAmount;
    
    private List<InternInvoiceSubItem> subItems;

    // CUSTOM:TEK/MEB:06.12.2026: freie Zusatzdaten je Position (Schluessel/Wert) wie der Kopf
    // (metadata.additionalData). Traeger fuer eigene Zwischenfelder des pflegbaren Mappings
    // (items/item/additionalData/entry[@key]); weder die Standard-Mappings noch die Konvertierung
    // nach Mustang lesen sie. Vorgabe null: ohne Eintraege schreibt der Codec nichts (Ausgabe
    // byte-gleich zum Stand ohne dieses Feld). Unterpositionen haben es bewusst nicht.
    private Map<String, String> additionalData;

    public InternInvoiceItem() {
        this.amounts = new InternItemAmounts();
        this.masterData = new InternItemMasterData();
        this.text = new InternItemText();
        this.references = new InternItemReferences();
        this.specialFlags = new InternItemSpecialFlags();
        this.subItems = new ArrayList<>();
    }

    // Getter und Setter
    public InternItemAmounts getAmounts() {
        return amounts;
    }

    public void setAmounts(InternItemAmounts amounts) {
        this.amounts = amounts;
    }

    public InternItemMasterData getMasterData() {
        return masterData;
    }

    public void setMasterData(InternItemMasterData masterData) {
        this.masterData = masterData;
    }

    public InternItemText getText() {
        return text;
    }

    public void setText(InternItemText text) {
        this.text = text;
    }

    public InternItemReferences getReferences() {
        return references;
    }

    public void setReferences(InternItemReferences references) {
        this.references = references;
    }

    public InternItemSpecialFlags getSpecialFlags() {
        return specialFlags;
    }

    public void setSpecialFlags(InternItemSpecialFlags specialFlags) {
        this.specialFlags = specialFlags;
    }

    public LocalDate getDate() {
        return date;
    }

    public void setDate(LocalDate date) {
        this.date = date;
    }

    public Boolean getDontPrint() {
        return dontPrint;
    }

    public void setDontPrint(Boolean dontPrint) {
        this.dontPrint = dontPrint;
    }

    public Boolean getDontPrintPrice() {
        return dontPrintPrice;
    }

    public void setDontPrintPrice(Boolean dontPrintPrice) {
        this.dontPrintPrice = dontPrintPrice;
    }

    public Boolean getPrintPosition() {
        return printPosition;
    }

    public void setPrintPosition(Boolean printPosition) {
        this.printPosition = printPosition;
    }

    public String getInventory() {
        return inventory;
    }

    public void setInventory(String inventory) {
        this.inventory = inventory;
    }

    public Boolean getIsBom() {
        return isBom;
    }

    public void setIsBom(Boolean isBom) {
        this.isBom = isBom;
    }

    public LocalDate getServiceDate() {
        return serviceDate;
    }

    public void setServiceDate(LocalDate serviceDate) {
        this.serviceDate = serviceDate;
    }

    public BigDecimal getQuantity() {
        return quantity;
    }

    public void setQuantity(BigDecimal quantity) {
        this.quantity = quantity;
    }

    public String getPosition() {
        return position;
    }

    public void setPosition(String position) {
        this.position = position;
    }

    public String getUserPos() {
        return userPos;
    }

    public void setUserPos(String userPos) {
        this.userPos = userPos;
    }

    public String getUnit() {
        return unit;
    }

    public void setUnit(String unit) {
        this.unit = unit;
    }

    public String getMaterialCostType() {
        return materialCostType;
    }

    public void setMaterialCostType(String materialCostType) {
        this.materialCostType = materialCostType;
    }

    public BigDecimal getMaterialCostAmount() {
        return materialCostAmount;
    }

    public void setMaterialCostAmount(BigDecimal materialCostAmount) {
        this.materialCostAmount = materialCostAmount;
    }

    public List<InternInvoiceSubItem> getSubItems() {
        return subItems;
    }

    public void setSubItems(List<InternInvoiceSubItem> subItems) {
        this.subItems = subItems;
    }
    
    public void addSubItem(InternInvoiceSubItem subItem) {
        this.subItems.add(subItem);
    }

    // CUSTOM:TEK/MEB:06.12.2026: Zusatzdaten je Position; null = keine (siehe Feld)
    public Map<String, String> getAdditionalData() {
        return additionalData;
    }

    public void setAdditionalData(Map<String, String> additionalData) {
        this.additionalData = additionalData;
    }

    public void addAdditionalData(String key, String value) {
        if (this.additionalData == null) {
            this.additionalData = new HashMap<>();
        }
        this.additionalData.put(key, value);
    }
}