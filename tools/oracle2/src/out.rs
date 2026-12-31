//! Little-endian record writer shared by both binaries.
#[derive(Default)]
pub struct Out(pub Vec<u8>);

#[allow(dead_code)]
impl Out {
    pub fn u8(&mut self, v: u8) { self.0.push(v) }
    pub fn u16(&mut self, v: u16) { self.0.extend(v.to_le_bytes()) }
    pub fn i16(&mut self, v: i16) { self.0.extend(v.to_le_bytes()) }
    pub fn u32(&mut self, v: u32) { self.0.extend(v.to_le_bytes()) }
    pub fn i32(&mut self, v: i32) { self.0.extend(v.to_le_bytes()) }
    pub fn u64(&mut self, v: u64) { self.0.extend(v.to_le_bytes()) }
    pub fn i64(&mut self, v: i64) { self.0.extend(v.to_le_bytes()) }
    pub fn f32(&mut self, v: f32) { self.0.extend(v.to_le_bytes()) }
    pub fn f64(&mut self, v: f64) { self.0.extend(v.to_le_bytes()) }
    pub fn v3(&mut self, v: [f64; 3]) { v.iter().for_each(|x| self.f64(*x)) }
    /// `bytes`, zero padded (or refused) to exactly `n`.
    pub fn fixed(&mut self, bytes: &[u8], n: usize) {
        assert!(bytes.len() <= n, "{} bytes do not fit in {n}", bytes.len());
        self.0.extend(bytes);
        self.0.resize(self.0.len() + n - bytes.len(), 0);
    }
    /// Writes the file after checking that it holds whole records.
    pub fn save(&self, dir: &str, name: &str, record: usize) {
        assert!(self.0.len() % record == 0, "{name}: {} is not a multiple of {record}", self.0.len());
        std::fs::write(format!("{dir}/{name}"), &self.0).unwrap();
        println!("{name}: {} records of {record} bytes", self.0.len() / record);
    }
}
