/// Where the platform keeps files. Files on a computer, for example, or the storage of a browser.
#[uniffi::export(rust, foreign)]
pub trait Storage: Send + Sync {
    /// Returns nothing if there is no such file.
    fn read(&self, name: String) -> Result<Option<Vec<u8>>, StorageError>;

    /// Has to leave either the old or the new contents, even if the device dies halfway through.
    fn write(&self, name: String, contents: Vec<u8>) -> Result<(), StorageError>;
}

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum StorageError {
    #[error("The storage doesn't work: {reason}")]
    Failed { reason: String },
}

impl From<uniffi::UnexpectedUniFFICallbackError> for StorageError {
    fn from(error: uniffi::UnexpectedUniFFICallbackError) -> Self {
        Self::Failed { reason: error.reason }
    }
}

#[cfg(not(target_arch = "wasm32"))]
pub use files::open_directory;

#[cfg(not(target_arch = "wasm32"))]
mod files {
    use std::fs::{self, File};
    use std::io::{self, ErrorKind, Write};
    use std::path::PathBuf;
    use std::sync::Arc;

    use super::{Storage, StorageError};

    struct Directory(PathBuf);

    /// Keeps the files in a directory, which is created if needed.
    #[uniffi::export]
    pub fn open_directory(path: String) -> Result<Arc<dyn Storage>, StorageError> {
        fs::create_dir_all(&path)?;
        Ok(Arc::new(Directory(path.into())))
    }

    impl From<io::Error> for StorageError {
        fn from(error: io::Error) -> Self {
            Self::Failed { reason: error.to_string() }
        }
    }

    impl Storage for Directory {
        fn read(&self, name: String) -> Result<Option<Vec<u8>>, StorageError> {
            match fs::read(self.0.join(name)) {
                Ok(contents) => Ok(Some(contents)),
                Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
                Err(error) => Err(error.into()),
            }
        }

        fn write(&self, name: String, contents: Vec<u8>) -> Result<(), StorageError> {
            let temporary = self.0.join(format!("{name}.tmp"));
            let mut file = File::create(&temporary)?;
            file.write_all(&contents)?;
            file.sync_all()?;
            Ok(fs::rename(temporary, self.0.join(name))?)
        }
    }
}
