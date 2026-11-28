// =====================================================
// SCRIPT DE INICIALIZACIÓN MONGODB - BODEGA PEIRANO (AMPLIADO)
// Base de datos: BodegaPeiranoDB
// Datos Maestros (Ubigeos, Categorias, Productos, Clientes, Almacenes)
// =====================================================

db = db.getSiblingDB('BodegaPeiranoDB');

print("Limpiando colecciones anteriores...");
db.ubigeo.deleteMany({});
db.categoria.deleteMany({});
db.producto.deleteMany({});
db.cliente.deleteMany({});
db.almacen.deleteMany({});
db.metodo_pago.deleteMany({});

print("Insertando Ubigeos...");
db.ubigeo.insertMany([
    { _id: "150101", distrito: "Lima", provincia: "Lima", departamento: "Lima" },
    { _id: "150102", distrito: "Asia", provincia: "Cañete", departamento: "Lima" },
    { _id: "150103", distrito: "Chilca", provincia: "Cañete", departamento: "Lima" },
    { _id: "150104", distrito: "Mala", provincia: "Cañete", departamento: "Lima" },
    { _id: "150105", distrito: "San Vicente de Cañete", provincia: "Cañete", departamento: "Lima" },
    { _id: "150106", distrito: "Imperial", provincia: "Cañete", departamento: "Lima" },
    { _id: "150108", distrito: "Lunahuana", provincia: "Cañete", departamento: "Lima" },
    { _id: "150201", distrito: "Arequipa", provincia: "Arequipa", departamento: "Arequipa" },
    { _id: "150202", distrito: "Cayma", provincia: "Arequipa", departamento: "Arequipa" },
    { _id: "150203", distrito: "Yanahuara", provincia: "Arequipa", departamento: "Arequipa" },
    { _id: "150301", distrito: "Cusco", provincia: "Cusco", departamento: "Cusco" },
    { _id: "150302", distrito: "San Jeronimo", provincia: "Cusco", departamento: "Cusco" },
    { _id: "150401", distrito: "Trujillo", provincia: "Trujillo", departamento: "La Libertad" },
    { _id: "150402", distrito: "Victor Larco", provincia: "Trujillo", departamento: "La Libertad" },
    { _id: "150501", distrito: "Piura", provincia: "Piura", departamento: "Piura" },
    { _id: "150502", distrito: "Castilla", provincia: "Piura", departamento: "Piura" }
]);

const ahora = new Date();

print("Insertando Categorías...");
db.categoria.insertMany([
    { _id: 1, nombre: "Pisco",    descripcion: "Destilados de uva",                 codigo_categoria: "PIS", estado: true, fecha_creacion: ahora },
    { _id: 2, nombre: "Vino",     descripcion: "Vinos tintos, blancos y semisecos", codigo_categoria: "VIN", estado: true, fecha_creacion: ahora },
    { _id: 3, nombre: "Sangría",  descripcion: "Bebidas a base de vino y frutas",   codigo_categoria: "SAN", estado: true, fecha_creacion: ahora },
    { _id: 4, nombre: "Jarabes",  descripcion: "Jarabes para coctelería",           codigo_categoria: "JAR", estado: true, fecha_creacion: ahora }
]);

print("Insertando Productos (variedad de precios para filtro max_price)...");
db.producto.insertMany([
    // PISCOS (Cat 1)
    { _id: 1,  nombre: "PISCO QUEBRANTA 750ml",   descripcion: "Pisco puro",     codigo_barras_sku: "P-001", unidad_medida: "750ml", precio_unitario: 30.00,  id_categoria: 1, estado: true, fecha_creacion: ahora },
    { _id: 2,  nombre: "PISCO ITALIA 750ml",      descripcion: "Pisco puro",     codigo_barras_sku: "P-002", unidad_medida: "750ml", precio_unitario: 32.00,  id_categoria: 1, estado: true, fecha_creacion: ahora },
    { _id: 3,  nombre: "PISCO ACHOLADO 750ml",    descripcion: "Pisco acholado", codigo_barras_sku: "P-003", unidad_medida: "750ml", precio_unitario: 28.00,  id_categoria: 1, estado: true, fecha_creacion: ahora },
    { _id: 4,  nombre: "PISCO QUEBRANTA GALON",   descripcion: "Galón",          codigo_barras_sku: "P-004", unidad_medida: "Galon", precio_unitario: 120.00, id_categoria: 1, estado: true, fecha_creacion: ahora },
    { _id: 5,  nombre: "PISCO ITALIA GALON",      descripcion: "Galón",          codigo_barras_sku: "P-005", unidad_medida: "Galon", precio_unitario: 125.00, id_categoria: 1, estado: true, fecha_creacion: ahora },
    { _id: 6,  nombre: "PISCO ACHOLADO GALON",    descripcion: "Galón",          codigo_barras_sku: "P-006", unidad_medida: "Galon", precio_unitario: 115.00, id_categoria: 1, estado: true, fecha_creacion: ahora },
    // VINOS (Cat 2)
    { _id: 7,  nombre: "VINO EUMA TINTO SECO",     descripcion: "Vino",           codigo_barras_sku: "V-001", unidad_medida: "750ml", precio_unitario: 22.00,  id_categoria: 2, estado: true, fecha_creacion: ahora },
    { _id: 8,  nombre: "VINO EUMA TINTO SEMISECO", descripcion: "Vino",           codigo_barras_sku: "V-002", unidad_medida: "750ml", precio_unitario: 22.00,  id_categoria: 2, estado: true, fecha_creacion: ahora },
    { _id: 9,  nombre: "VINO EUMA BLANCO",         descripcion: "Vino",           codigo_barras_sku: "V-003", unidad_medida: "750ml", precio_unitario: 20.00,  id_categoria: 2, estado: true, fecha_creacion: ahora },
    { _id: 14, nombre: "VINO RESERVADO MALBEC",    descripcion: "Vino Premium",   codigo_barras_sku: "V-004", unidad_medida: "750ml", precio_unitario: 65.00,  id_categoria: 2, estado: true, fecha_creacion: ahora },
    // SANGRÍAS (Cat 3)
    { _id: 10, nombre: "SANGRIA TINTA 1L",         descripcion: "Sangría",        codigo_barras_sku: "S-001", unidad_medida: "1L",    precio_unitario: 12.00,  id_categoria: 3, estado: true, fecha_creacion: ahora },
    { _id: 11, nombre: "SANGRIA BLANCA 1L",        descripcion: "Sangría",        codigo_barras_sku: "S-002", unidad_medida: "1L",    precio_unitario: 12.00,  id_categoria: 3, estado: true, fecha_creacion: ahora },
    // JARABES (Cat 4)
    { _id: 12, nombre: "JARABE GOMA 750ml",        descripcion: "Jarabe",         codigo_barras_sku: "J-001", unidad_medida: "750ml", precio_unitario: 7.50,   id_categoria: 4, estado: true, fecha_creacion: ahora },
    { _id: 13, nombre: "JARABE GRANADINA 750ml",   descripcion: "Jarabe",         codigo_barras_sku: "J-002", unidad_medida: "750ml", precio_unitario: 8.50,   id_categoria: 4, estado: true, fecha_creacion: ahora }
]);

print("Insertando Clientes (activos, inactivos y varios tipos de documento)...");
db.cliente.insertMany([
    { _id: 1, tipo_documento: 'DNI', numero_documento: '72145678',    nombre: 'Sebastian',          apellido: 'Alvarez', correo: 'seba@mail.com',   telefono: '987654321', fecha_nacimiento: '1990-05-15', ubigeo_id: '150101', estado: true,  fecha_creacion: ahora },
    { _id: 2, tipo_documento: 'DNI', numero_documento: '45678912',    nombre: 'Angel',              apellido: 'Perez',   correo: 'angel@mail.com',  telefono: '999888777', fecha_nacimiento: '1985-08-20', ubigeo_id: '150102', estado: true,  fecha_creacion: ahora },
    { _id: 3, tipo_documento: 'CE',  numero_documento: '00123456',    nombre: 'Valeriano',          apellido: 'Gomez',   correo: 'vale@mail.com',   telefono: '912345678', fecha_nacimiento: '1982-12-10', ubigeo_id: '150103', estado: true,  fecha_creacion: ahora },
    { _id: 4, tipo_documento: 'DNI', numero_documento: '12345678',    nombre: 'Maria',              apellido: 'Sosa',    correo: 'maria@mail.com',  telefono: '955444333', fecha_nacimiento: '1995-03-25', ubigeo_id: '150101', estado: false, fecha_creacion: ahora }, // Inactivo
    { _id: 5, tipo_documento: 'RUC', numero_documento: '20123456789', nombre: 'Distribuidora Asia', apellido: 'SAC',     correo: 'ventas@asia.pe',  telefono: '944333222', fecha_nacimiento: '1990-01-01', ubigeo_id: '150102', estado: true,  fecha_creacion: ahora },
    { _id: 6, tipo_documento: 'RUC', numero_documento: '20987654321', nombre: 'Restaurante El Sol', apellido: 'EIRL',    correo: 'admin@elsol.pe',  telefono: '911222333', fecha_nacimiento: '1988-04-12', ubigeo_id: '150401', estado: true,  fecha_creacion: ahora },
    { _id: 7, tipo_documento: 'DNI', numero_documento: '87654321',    nombre: 'Carlos',             apellido: 'Peirano', correo: 'carlos@mail.com', telefono: '900111222', fecha_nacimiento: '1992-09-10', ubigeo_id: '150103', estado: false, fecha_creacion: ahora }, // Inactivo
    { _id: 8, tipo_documento: 'CE',  numero_documento: '00987654',    nombre: 'Lucia',              apellido: 'Rossi',   correo: 'lucia@mail.com',  telefono: '933444555', fecha_nacimiento: '1994-11-22', ubigeo_id: '150101', estado: true,  fecha_creacion: ahora }
]);

print("Insertando Almacenes...");
db.almacen.insertMany([
    { _id: 1, nombre: "Bodega Principal - Asia", ubicacion: "Av. Principal 123, Asia",  codigo_almacen: "BOD-001", ubigeo_id: "150102", estado: "Activo", fecha_creacion: ahora },
    { _id: 2, nombre: "Bodega Costa Azul",       ubicacion: "Carretera Panamericana Sur", codigo_almacen: "BOD-002", ubigeo_id: "150103", estado: "Activo", fecha_creacion: ahora },
    { _id: 3, nombre: "Bodega Norteña",          ubicacion: "Industrial Mz A Lt 5",       codigo_almacen: "BOD-003", ubigeo_id: "150401", estado: "Activo", fecha_creacion: ahora },
    { _id: 4, nombre: "Almacén Central Lima",    ubicacion: "San Isidro 321",             codigo_almacen: "BOD-007", ubigeo_id: "150101", estado: "Activo", fecha_creacion: ahora }
]);

print("Insertando Métodos de Pago...");
db.metodo_pago.insertMany([
    { _id: 1, nombre: 'Efectivo',           es_electronico: false, estado: true },
    { _id: 2, nombre: 'Yape',               es_electronico: true,  estado: true },
    { _id: 3, nombre: 'Plin',               es_electronico: true,  estado: true },
    { _id: 4, nombre: 'Tarjeta Visa',       es_electronico: true,  estado: true },
    { _id: 5, nombre: 'Transferencia BCP',  es_electronico: true,  estado: true }
]);

print("✅ MongoDB: Datos maestros ampliados de Bodega Peirano inicializados con éxito.");
